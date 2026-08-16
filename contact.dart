import 'package:equatable/equatable.dart';

/// A single contact/lead row, post-import and post-normalization.
/// [phoneNational] is the deduplication/DNC-matching key — always the
/// normalized 10-digit Indian number when [phoneValid] is true.
class Contact extends Equatable {
  final String id; // uuid, generated at import time
  final String outreachListId;
  final String? customerName;
  final String? firstName;
  final String? lastName;
  final String phoneRaw;
  final String? phoneNational; // normalized 10-digit, null if invalid
  final String? phoneE164;
  final String? alternatePhoneRaw;
  final String? alternatePhoneNational;
  final String? email;
  final String? company;
  final String? city;
  final String? state;
  final String? address;
  final String? leadId;
  final String? source;
  final Map<String, String> customFields;
  final bool phoneValid;
  final String? phoneInvalidReason;
  final bool isDuplicate; // duplicate of another row within the same import batch
  final String? duplicateOfContactId;
  final DateTime createdAt;

  const Contact({
    required this.id,
    required this.outreachListId,
    this.customerName,
    this.firstName,
    this.lastName,
    required this.phoneRaw,
    this.phoneNational,
    this.phoneE164,
    this.alternatePhoneRaw,
    this.alternatePhoneNational,
    this.email,
    this.company,
    this.city,
    this.state,
    this.address,
    this.leadId,
    this.source,
    this.customFields = const {},
    required this.phoneValid,
    this.phoneInvalidReason,
    this.isDuplicate = false,
    this.duplicateOfContactId,
    required this.createdAt,
  });

  String get displayName {
    if (customerName != null && customerName!.trim().isNotEmpty) {
      return customerName!.trim();
    }
    final combined = [firstName, lastName]
        .where((s) => s != null && s.trim().isNotEmpty)
        .join(' ');
    return combined.isNotEmpty ? combined : 'Unnamed Contact';
  }

  Contact copyWith({
    bool? isDuplicate,
    String? duplicateOfContactId,
  }) {
    return Contact(
      id: id,
      outreachListId: outreachListId,
      customerName: customerName,
      firstName: firstName,
      lastName: lastName,
      phoneRaw: phoneRaw,
      phoneNational: phoneNational,
      phoneE164: phoneE164,
      alternatePhoneRaw: alternatePhoneRaw,
      alternatePhoneNational: alternatePhoneNational,
      email: email,
      company: company,
      city: city,
      state: state,
      address: address,
      leadId: leadId,
      source: source,
      customFields: customFields,
      phoneValid: phoneValid,
      phoneInvalidReason: phoneInvalidReason,
      isDuplicate: isDuplicate ?? this.isDuplicate,
      duplicateOfContactId: duplicateOfContactId ?? this.duplicateOfContactId,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'id': id,
      'outreach_list_id': outreachListId,
      'customer_name': customerName,
      'first_name': firstName,
      'last_name': lastName,
      'phone_raw': phoneRaw,
      'phone_national': phoneNational,
      'phone_e164': phoneE164,
      'alt_phone_raw': alternatePhoneRaw,
      'alt_phone_national': alternatePhoneNational,
      'email': email,
      'company': company,
      'city': city,
      'state': state,
      'address': address,
      'lead_id': leadId,
      'source': source,
      'custom_fields_json': _encodeCustomFields(customFields),
      'phone_valid': phoneValid ? 1 : 0,
      'phone_invalid_reason': phoneInvalidReason,
      'is_duplicate': isDuplicate ? 1 : 0,
      'duplicate_of_contact_id': duplicateOfContactId,
      'created_at': createdAt.toIso8601String(),
      // call-progress columns default at insert time; see app_database.dart
      'call_status': 'pending', // pending | completed | skipped
      'dnc': 0,
    };
  }

  static String _encodeCustomFields(Map<String, String> fields) {
    if (fields.isEmpty) return '{}';
    final entries = fields.entries
        .map((e) => '"${_escape(e.key)}":"${_escape(e.value)}"')
        .join(',');
    return '{$entries}';
  }

  static String _escape(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('"', '\\"');

  @override
  List<Object?> get props => [id];
}
