/// The canonical contact fields a spreadsheet column can be mapped to.
enum ContactField {
  customerName,
  firstName,
  lastName,
  phone,
  alternatePhone,
  email,
  company,
  city,
  state,
  address,
  leadId,
  source,
  ignore, // column exists but user chose not to import it
  custom, // imported as-is into custom_fields_json
}

/// Guesses a [ContactField] for each header string in an uploaded file.
/// This is a starting point shown to the user on the mapping screen —
/// never applied silently. The user confirms or overrides every column
/// before import runs (spec section 4: "manual mapping").
class ColumnMapper {
  static final Map<ContactField, List<String>> _keywords = {
    ContactField.customerName: ['customer name', 'name', 'full name', 'contact name', 'lead name'],
    ContactField.firstName: ['first name', 'firstname', 'fname'],
    ContactField.lastName: ['last name', 'lastname', 'lname', 'surname'],
    ContactField.phone: [
      'phone', 'mobile', 'contact number', 'phone number', 'mobile number',
      'cell', 'primary phone', 'contact no', 'ph no', 'number'
    ],
    ContactField.alternatePhone: [
      'alternate phone', 'alt phone', 'secondary phone', 'phone 2',
      'alternate number', 'alt number', 'alt mobile'
    ],
    ContactField.email: ['email', 'e-mail', 'email address', 'mail id'],
    ContactField.company: ['company', 'organization', 'organisation', 'business name', 'firm'],
    ContactField.city: ['city', 'town'],
    ContactField.state: ['state', 'province'],
    ContactField.address: ['address', 'location', 'full address'],
    ContactField.leadId: ['lead id', 'leadid', 'lead no', 'id', 'ref id', 'reference id'],
    ContactField.source: ['source', 'lead source', 'campaign'],
  };

  /// Returns a best-guess mapping for each header, in header order.
  /// A header that matches nothing maps to [ContactField.custom] (kept,
  /// not silently discarded) so the user can decide on the mapping screen.
  static Map<String, ContactField> suggestMapping(List<String> headers) {
    final result = <String, ContactField>{};
    final claimed = <ContactField>{};

    for (final header in headers) {
      final normalized = header.trim().toLowerCase();
      ContactField? best;

      // Exact keyword match first, longest keyword wins ties (avoids
      // "name" grabbing a "first name" column before firstName does).
      var bestLen = -1;
      for (final entry in _keywords.entries) {
        if (claimed.contains(entry.key)) continue;
        for (final kw in entry.value) {
          if (normalized == kw || normalized.contains(kw)) {
            if (kw.length > bestLen) {
              bestLen = kw.length;
              best = entry.key;
            }
          }
        }
      }

      if (best != null) {
        result[header] = best;
        claimed.add(best);
      } else {
        result[header] = ContactField.custom;
      }
    }
    return result;
  }
}
