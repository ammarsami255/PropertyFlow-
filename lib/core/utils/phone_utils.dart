/// Utility class for Egyptian phone number validation and normalization.
class PhoneUtils {
  /// Normalizes an Egyptian phone number to standard format: `201XXXXXXXXX` (12 digits).
  ///
  /// Accepted inputs:
  /// - `01012345678`
  /// - `+201012345678`
  /// - `00201012345678`
  /// - `201012345678`
  /// - Inputs with spaces, dashes, or parentheses (e.g., `010-1234-5678`, `+20 10 1234 5678`)
  ///
  /// Returns null if the phone number is not a valid Egyptian mobile number.
  static String? normalizeEgyptianPhone(String? input) {
    if (input == null) return null;

    // 1. Remove all non-digit characters (including +, -, spaces, parentheses)
    String digits = input.replaceAll(RegExp(r'\D'), '');

    // 2. Handle international prefix '0020' -> '20'
    if (digits.startsWith('0020')) {
      digits = digits.substring(2);
    }

    // 3. Handle local prefix '01' (11 digits total) -> convert to '201...'
    if (digits.startsWith('01') && digits.length == 11) {
      digits = '2$digits';
    }

    // 4. Validate resulting format: must be 12 digits, starting with 201 followed by 0, 1, 2, or 5
    // Egyptian mobile operators:
    // 010: Vodafone
    // 011: Etisalat
    // 012: Orange
    // 015: WE
    final egRegex = RegExp(r'^201[0125]\d{8}$');
    if (egRegex.hasMatch(digits)) {
      return digits;
    }

    return null;
  }

  /// Checks whether an input string is a valid Egyptian phone number.
  static bool isValidEgyptianPhone(String? input) {
    return normalizeEgyptianPhone(input) != null;
  }
}
