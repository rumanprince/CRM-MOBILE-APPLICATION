import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../services/column_mapper.dart';
import '../services/contact_import_pipeline.dart';
import '../services/file_import_service.dart';

enum _Step { pickFile, mapColumns, summary }

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  _Step _step = _Step.pickFile;
  bool _busy = false;
  String? _error;

  File? _pickedFile;
  ParsedSheet? _sheet;
  Map<String, ContactField> _mapping = {};
  ImportResult? _result;
  final _listNameController = TextEditingController(text: 'New List');

  Future<void> _pickFile() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xls', 'xlsx'],
      );
      if (result == null || result.files.single.path == null) {
        setState(() => _busy = false);
        return;
      }
      final file = File(result.files.single.path!);
      final sheet = await FileImportService.parse(file);
      if (sheet.rows.isEmpty) {
        throw const FormatException('No data rows found in the file.');
      }
      final mapping = ColumnMapper.suggestMapping(sheet.headers);
      setState(() {
        _pickedFile = file;
        _sheet = sheet;
        _mapping = mapping;
        _step = _Step.mapColumns;
        _busy = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _busy = false;
      });
    }
  }

  Future<void> _confirmImport() async {
    if (_sheet == null) return;
    if (!_mapping.values.contains(ContactField.phone)) {
      setState(() => _error =
          'You must map a column to Phone Number before importing.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    final listId = const Uuid().v4();
    final result = ContactImportPipeline.run(
      sheet: _sheet!,
      mapping: _mapping,
      outreachListId: listId,
    );

    final db = AppDatabase.instance;
    await db.insertOutreachList(
      id: listId,
      name: _listNameController.text.trim().isEmpty
          ? 'Untitled List'
          : _listNameController.text.trim(),
      sourceFileName: _pickedFile?.path.split('/').last,
    );
    await db.insertContactsBatch(result.contacts);
    await db.updateOutreachListCounts(
      id: listId,
      total: result.totalRows,
      valid: result.validCount,
      invalid: result.invalidCount,
      duplicate: result.duplicateCount,
    );

    setState(() {
      _result = result;
      _step = _Step.summary;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Import Contacts')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _busy
            ? const Center(child: CircularProgressIndicator())
            : _buildStep(),
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case _Step.pickFile:
        return _buildPickFile();
      case _Step.mapColumns:
        return _buildMapColumns();
      case _Step.summary:
        return _buildSummary();
    }
  }

  Widget _buildPickFile() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Upload a CSV, XLS, or XLSX file containing your customer list.',
          style: TextStyle(fontSize: 16),
        ),
        const SizedBox(height: 16),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
        ElevatedButton.icon(
          onPressed: _pickFile,
          icon: const Icon(Icons.upload_file),
          label: const Text('Choose File'),
        ),
      ],
    );
  }

  Widget _buildMapColumns() {
    final headers = _sheet!.headers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _listNameController,
          decoration: const InputDecoration(labelText: 'List Name'),
        ),
        const SizedBox(height: 8),
        Text('${_sheet!.rows.length} rows detected. Confirm column mapping:',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: headers.length,
            itemBuilder: (context, i) {
              final header = headers[i];
              final sample = _sheet!.rows.isNotEmpty
                  ? _sheet!.rows.first[i]
                  : '';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(header,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          Text('e.g. "$sample"',
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward, size: 16),
                    Expanded(
                      flex: 2,
                      child: DropdownButton<ContactField>(
                        isExpanded: true,
                        value: _mapping[header],
                        items: ContactField.values
                            .map((f) => DropdownMenuItem(
                                value: f, child: Text(_fieldLabel(f))))
                            .toList(),
                        onChanged: (f) {
                          if (f != null) setState(() => _mapping[header] = f);
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: _confirmImport,
          child: const Text('Validate & Import'),
        ),
      ],
    );
  }

  Widget _buildSummary() {
    final r = _result!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.check_circle, color: Colors.green, size: 48),
        const SizedBox(height: 12),
        Text('Import complete', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        _statRow('Total rows', r.totalRows.toString()),
        _statRow('Valid numbers', r.validCount.toString()),
        _statRow('Invalid numbers', r.invalidCount.toString()),
        _statRow('Duplicates skipped', r.duplicateCount.toString()),
        const Spacer(),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Done'),
        ),
      ],
    );
  }

  Widget _statRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(label), Text(value, style: const TextStyle(fontWeight: FontWeight.bold))],
        ),
      );

  String _fieldLabel(ContactField f) {
    switch (f) {
      case ContactField.customerName:
        return 'Customer Name';
      case ContactField.firstName:
        return 'First Name';
      case ContactField.lastName:
        return 'Last Name';
      case ContactField.phone:
        return 'Phone Number';
      case ContactField.alternatePhone:
        return 'Alternate Phone';
      case ContactField.email:
        return 'Email';
      case ContactField.company:
        return 'Company';
      case ContactField.city:
        return 'City';
      case ContactField.state:
        return 'State';
      case ContactField.address:
        return 'Address';
      case ContactField.leadId:
        return 'Lead ID';
      case ContactField.source:
        return 'Source';
      case ContactField.ignore:
        return "Don't Import";
      case ContactField.custom:
        return 'Custom Field';
    }
  }
}
