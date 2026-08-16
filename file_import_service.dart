import 'dart:io';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

/// Raw, unvalidated tabular data read off disk — headers plus rows of
/// string cells. Validation/normalization happens later in
/// ContactImportPipeline, not here: this service's only job is turning
/// a file on disk into strings.
class ParsedSheet {
  final List<String> headers;
  final List<List<String>> rows;
  ParsedSheet({required this.headers, required this.rows});
}

class FileImportService {
  /// Dispatches by extension. Throws [FormatException] for anything
  /// else — caller shows that to the user rather than guessing.
  static Future<ParsedSheet> parse(File file) async {
    final ext = file.path.split('.').last.toLowerCase();
    switch (ext) {
      case 'csv':
        return _parseCsv(file);
      case 'xlsx':
      case 'xls':
        return _parseExcel(file);
      default:
        throw FormatException(
            'Unsupported file type ".$ext" — please upload CSV, XLS, or XLSX.');
    }
  }

  static Future<ParsedSheet> _parseCsv(File file) async {
    final content = await file.readAsString();
    final rows = const CsvToListConverter(
      shouldParseNumbers: false,
      eol: null, // auto-detect \n vs \r\n
    ).convert(content);

    if (rows.isEmpty) {
      throw const FormatException('File is empty.');
    }

    final headers = rows.first.map((e) => e.toString().trim()).toList();
    final dataRows = rows
        .skip(1)
        .where((r) => r.any((cell) => cell.toString().trim().isNotEmpty))
        .map((r) => _padOrTrim(
            r.map((e) => e.toString().trim()).toList(), headers.length))
        .toList();

    return ParsedSheet(headers: headers, rows: dataRows);
  }

  static Future<ParsedSheet> _parseExcel(File file) async {
    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    if (excel.tables.isEmpty) {
      throw const FormatException('Workbook has no sheets.');
    }
    // Use the first non-empty sheet — matches the common case of a
    // single-sheet contact export. Multi-sheet selection is a Phase 1
    // follow-up, not blocking for the core import flow.
    final sheetName = excel.tables.keys.firstWhere(
      (name) => excel.tables[name]!.maxRows > 0,
      orElse: () => excel.tables.keys.first,
    );
    final sheet = excel.tables[sheetName]!;

    if (sheet.maxRows == 0) {
      throw const FormatException('Sheet is empty.');
    }

    final allRows = sheet.rows
        .map((row) => row.map((cell) => cell?.value?.toString().trim() ?? '').toList())
        .toList();

    final headers = allRows.first;
    final dataRows = allRows
        .skip(1)
        .where((r) => r.any((cell) => cell.trim().isNotEmpty))
        .map((r) => _padOrTrim(r, headers.length))
        .toList();

    return ParsedSheet(headers: headers, rows: dataRows);
  }

  static List<String> _padOrTrim(List<String> row, int length) {
    if (row.length == length) return row;
    if (row.length > length) return row.sublist(0, length);
    return [...row, ...List.filled(length - row.length, '')];
  }
}
