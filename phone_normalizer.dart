/// Normalizes and validates Indian phone numbers for dedup, dialing,
/// and DNC matching. All comparisons in the app happen on the
/// normalized 10-digit form (e.g. "9876543210"), never on the raw
/// user-entered string, so "9876543210", "+919876543210",
/// "09876543210" and "91 98765 43210" all collapse to one contact.
library phone_normalizer;

enum PhoneValidity {
  valid,
  empty,
  tooShort,
  tooLong,
  invalidStartDigit, // Indian mobile numbers must start with 6-9
  unsupportedCountryCode,
  nonNumeric,
}

class NormalizedPhone {
  final String raw;
  final String? national10; // canonical 10-digit Indian number, null if invalid
  final String? e164; // +91XXXXXXXXXX form for dialing/display
  final PhoneValidity validity;
  final bool isInternational; // true if a non-+91 country code was detected

  const NormalizedPhone({
    required this.raw,
    required this.national10,
    required this.e164,
    required this.validity,
    required this.isInternational,
  });

  bool get isValid => validity == PhoneValidity.valid;

  @override
  String toString() =>
      'NormalizedPhone(raw: $raw, national10: $national10, valid: $isValid, validity: $validity)';
}

class PhoneNormalizer {
  // Indian mobile numbers: 10 digits, first digit 6-9.
  static final RegExp _indianMobile = RegExp(r'^[6-9]\d{9}$');
  static final RegExp _nonDigits = RegExp(r'[^\d+]');

  /// Strips everything except digits and a leading '+', then classifies
  /// and normalizes the number. Never throws — always returns a result
  /// with a validity code so the caller can report why a number failed.
  static NormalizedPhone normalize(String? input) {
    final raw = input ?? '';
    final trimmed = raw.trim();

    if (trimmed.isEmpty) {
      return NormalizedPhone(
        raw: raw,
        national10: null,
        e164: null,
        validity: PhoneValidity.empty,
        isInternational: false,
      );
    }

    // Strip spaces, hyphens, dots, parentheses — keep digits and a
    // single leading '+'.
    var cleaned = trimmed.replaceAll(_nonDigits, '');
    // A '+' surviving mid-string (e.g. "98+765") means non-numeric junk.
    final plusCount = '+'.allMatches(cleaned).length;
    if (plusCount > 1 || (plusCount == 1 && !cleaned.startsWith('+'))) {
      return NormalizedPhone(
        raw: raw,
        national10: null,
        e164: null,
        validity: PhoneValidity.nonNumeric,
        isInternational: false,
      );
    }

    var digits = cleaned.startsWith('+') ? cleaned.substring(1) : cleaned;

    if (digits.isEmpty) {
      return NormalizedPhone(
        raw: raw,
        national10: null,
        e164: null,
        validity: PhoneValidity.nonNumeric,
        isInternational: false,
      );
    }

    // Peel off known Indian prefixes to get to a bare 10-digit number:
    //   0XXXXXXXXXX   (11 digits, domestic trunk prefix)
    //   91XXXXXXXXXX  (12 digits, country code without +)
    //   +91XXXXXXXXXX (already stripped '+' above -> 91XXXXXXXXXX)
    String core = digits;
    if (core.length == 11 && core.startsWith('0')) {
      core = core.substring(1);
    } else if (core.length == 12 && core.startsWith('91')) {
      core = core.substring(2);
    } else if (core.length == 13 && core.startsWith('091')) {
      core = core.substring(3);
    }

    if (core.length == 10) {
      if (!_indianMobile.hasMatch(core)) {
        return NormalizedPhone(
          raw: raw,
          national10: null,
          e164: null,
          validity: PhoneValidity.invalidStartDigit,
          isInternational: false,
        );
      }
      return NormalizedPhone(
        raw: raw,
        national10: core,
        e164: '+91$core',
        validity: PhoneValidity.valid,
        isInternational: false,
      );
    }

    // Any other country code (e.g. +1, +44, +971 ...): recognized as
    // international, but out of scope for Indian-normalized dedup/DNC
    // matching in Phase 1. Flagged, not silently dropped.
    if (digits.length > 10 && cleaned.startsWith('+')) {
      return NormalizedPhone(
        raw: raw,
        national10: null,
        e164: '+$digits',
        validity: PhoneValidity.unsupportedCountryCode,
        isInternational: true,
      );
    }

    if (core.length < 10) {
      return NormalizedPhone(
        raw: raw,
        national10: null,
        e164: null,
        validity: PhoneValidity.tooShort,
        isInternational: false,
      );
    }

    return NormalizedPhone(
      raw: raw,
      national10: null,
      e164: null,
      validity: PhoneValidity.tooLong,
      isInternational: false,
    );
  }

  static String describeValidity(PhoneValidity v) {
    switch (v) {
      case PhoneValidity.valid:
        return 'Valid';
      case PhoneValidity.empty:
        return 'Empty phone number';
      case PhoneValidity.tooShort:
        return 'Number too short';
      case PhoneValidity.tooLong:
        return 'Number too long';
      case PhoneValidity.invalidStartDigit:
        return 'Indian mobile numbers must start with 6-9';
      case PhoneValidity.unsupportedCountryCode:
        return 'Non-Indian country code (not auto-normalized in Phase 1)';
      case PhoneValidity.nonNumeric:
        return 'Contains invalid characters';
    }
  }
}
