import 'package:uuid/uuid.dart';

import '../models/contact.dart';
import '../utils/phone_normalizer.dart';
import 'column_mapper.dart';
import 'file_import_service.dart';

class ImportResult {
  final List<Contact> contacts;
  final int totalRows;
  final int validCount;
  final int invalidCount;
  final int duplicateCount;
  ImportResult({
    required this.contacts,
    required this.totalRows,
    required this.validCount,
    required this.invalidCount,
    required this.duplicateCount,
  });
}

/// Turns a [ParsedSheet] + a confirmed header->field mapping into
/// validated, deduplicated [Contact] rows ready for insertion into an
/// outreach list. This is where every rule from spec section 5
/// (Contact validation) is enforced.
class ContactImportPipeline {
  static const _uuid = Uuid();

  static ImportResult run({
    required ParsedSheet sheet,
    required Map<String, ContactField> mapping,
    required String outreachListId,
    Set<String> existingNationalNumbers = const {},
  }) {
    final contacts = <Contact>[];
    final seenInBatch = <String>{}; // phone_national -> first contact id
    final seenIds = <String, String>{};
    var validCount = 0;
    var invalidCount = 0;
    var duplicateCount = 0;

    // Invert mapping: field -> header, so we can pull the right cell
    // per row without re-scanning the mapping each time.
    final fieldToHeader = <ContactField, String>{};
    mapping.forEach((header, field) {
      if (field != ContactField.ignore && field != ContactField.custom) {
        fieldToHeader[field] = header;
      }
    });
    final headerIndex = {
      for (var i = 0; i < sheet.headers.length; i++) sheet.headers[i]: i
    };
    final customHeaders = mapping.entries
        .where((e) => e.value == ContactField.custom)
        .map((e) => e.key)
        .toList();

    String? cell(List<String> row, ContactField field) {
      final header = fieldToHeader[field];
      if (header == null) return null;
      final idx = headerIndex[header];
      if (idx == null || idx >= row.length) return null;
      final v = row[idx].trim();
      return v.isEmpty ? null : v;
    }

    for (final row in sheet.rows) {
      final phoneRaw = cell(row, ContactField.phone) ?? '';
      final altPhoneRaw = cell(row, ContactField.alternatePhone);

      final normalized = PhoneNormalizer.normalize(phoneRaw);
      final altNormalized = altPhoneRaw != null
          ? PhoneNormalizer.normalize(altPhoneRaw)
          : null;

      final customFields = <String, String>{};
      for (final h in customHeaders) {
        final idx = headerIndex[h]!;
        if (idx < row.length && row[idx].trim().isNotEmpty) {
          customFields[h] = row[idx].trim();
        }
      }

      final id = _uuid.v4();
      var isDuplicate = false;
      String? duplicateOfId;

      if (normalized.isValid) {
        final key = normalized.national10!;
        if (seenInBatch.contains(key) || existingNationalNumbers.contains(key)) {
          isDuplicate = true;
          duplicateOfId = seenIds[key];
          duplicateCount++;
        } else {
          seenInBatch.add(key);
          seenIds[key] = id;
        }
      }

      final contact = Contact(
        id: id,
        outreachListId: outreachListId,
        customerName: cell(row, ContactField.customerName),
        firstName: cell(row, ContactField.firstName),
        lastName: cell(row, ContactField.lastName),
        phoneRaw: phoneRaw,
        phoneNational: normalized.national10,
        phoneE164: normalized.e164,
        alternatePhoneRaw: altPhoneRaw,
        alternatePhoneNational: altNormalized?.national10,
        email: cell(row, ContactField.email),
        company: cell(row, ContactField.company),
        city: cell(row, ContactField.city),
        state: cell(row, ContactField.state),
        address: cell(row, ContactField.address),
        leadId: cell(row, ContactField.leadId),
        source: cell(row, ContactField.source),
        customFields: customFields,
        phoneValid: normalized.isValid,
        phoneInvalidReason: normalized.isValid
            ? null
            : PhoneNormalizer.describeValidity(normalized.validity),
        isDuplicate: isDuplicate,
        duplicateOfContactId: duplicateOfId,
        createdAt: DateTime.now(),
      );

      if (normalized.isValid) {
        validCount++;
      } else {
        invalidCount++;
      }
      contacts.add(contact);
    }

    return ImportResult(
      contacts: contacts,
      totalRows: sheet.rows.length,
      validCount: validCount,
      invalidCount: invalidCount,
      duplicateCount: duplicateCount,
    );
  }
}
