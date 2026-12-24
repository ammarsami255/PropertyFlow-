/// Utility class for Egyptian phone number validation, normalization,
/// and contact action URI/message builders.
class PhoneUtils {
  /// Converts Arabic-Indic digits (`٠-٩`, U+0660–U+0669) and
  /// Extended Arabic-Indic digits (`۰-۹`, U+06F0–U+06F9) to ASCII `'0'-'9'`.
  static String normalizeDigits(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      if (rune >= 0x0660 && rune <= 0x0669) {
        buffer.writeCharCode(0x30 + (rune - 0x0660));
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        buffer.writeCharCode(0x30 + (rune - 0x06F0));
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  /// Normalizes an Egyptian phone number to standard format: `201XXXXXXXXX` (12 digits).
  ///
  /// Accepted inputs:
  /// - `01012345678`
  /// - `+201012345678`
  /// - `00201012345678`
  /// - `201012345678`
  /// - Arabic-Indic / Extended Arabic-Indic digits (e.g., `٠١٠١٢٣٤٥٦٧٨`)
  /// - Inputs with spaces, dashes, or parentheses (e.g., `010-1234-5678`, `+20 10 1234 5678`)
  ///
  /// Returns null if the phone number is not a valid Egyptian mobile number.
  static String? normalizeEgyptianPhone(String? input) {
    if (input == null) return null;

    // 1. Convert Arabic-Indic / Extended Arabic-Indic digits to ASCII digits
    final asciiInput = normalizeDigits(input);

    // 2. Remove all non-digit characters (including +, -, spaces, parentheses)
    String digits = asciiInput.replaceAll(RegExp(r'\D'), '');

    // 3. Handle international prefix '0020' -> '20'
    if (digits.startsWith('0020')) {
      digits = digits.substring(2);
    }

    // 4. Handle local prefix '01' (11 digits total) -> convert to '201...'
    if (digits.startsWith('01') && digits.length == 11) {
      digits = '2$digits';
    }

    // 5. Validate resulting format: must be 12 digits, starting with 201 followed by 0, 1, 2, or 5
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

  /// Returns local display format `01012345678` for valid normalized Egyptian numbers,
  /// otherwise returns trimmed [raw] (or `''` if null/blank).
  static String toLocalDisplay(String? raw) {
    final normalized = normalizeEgyptianPhone(raw);
    if (normalized != null) {
      return '0${normalized.substring(2)}';
    }
    return raw?.trim() ?? '';
  }

  /// Returns E.164 international format `+201012345678`, or `null` if invalid.
  static String? toE164(String? raw) {
    final normalized = normalizeEgyptianPhone(raw);
    if (normalized == null) return null;
    return '+$normalized';
  }

  /// Builds a `tel:+201012345678` URI, or returns `null` if invalid.
  static Uri? buildTelUri(String? raw) {
    final e164 = toE164(raw);
    if (e164 == null) return null;
    return Uri(scheme: 'tel', path: e164);
  }

  /// Builds a polite Arabic WhatsApp message using only real provided values.
  static String buildWhatsAppMessage({
    required String customerName,
    String? projectName,
    String? unitName,
  }) {
    final cleanName = customerName.trim();
    final cleanProject = projectName?.trim() ?? '';
    final cleanUnit = unitName?.trim() ?? '';

    final greeting =
        cleanName.isNotEmpty ? 'أهلاً بحضرتك أ/ $cleanName،' : 'أهلاً بحضرتك،';
    final buffer = StringBuffer(greeting);
    buffer.write(' أتواصل مع حضرتك بخصوص استفسارك');

    if (cleanProject.isNotEmpty && cleanUnit.isNotEmpty) {
      buffer.write(' عن الوحدة ($cleanUnit) في مشروع ($cleanProject)');
    } else if (cleanProject.isNotEmpty) {
      buffer.write(' عن مشروع ($cleanProject)');
    } else if (cleanUnit.isNotEmpty) {
      buffer.write(' عن الوحدة ($cleanUnit)');
    }

    buffer.write('. يسعدنا مساعدتك والإجابة عن أي تفاصيل في الوقت المناسب لحضرتك.');
    return buffer.toString();
  }

  /// Builds a `https://wa.me/201012345678?text=<encoded>` URI without `+`,
  /// or returns `null` if [phone] is invalid.
  static Uri? buildWhatsAppUri({
    required String phone,
    required String message,
  }) {
    final normalized = normalizeEgyptianPhone(phone);
    if (normalized == null) return null;
    final cleanMessage = message.trim();
    if (cleanMessage.isEmpty) {
      return Uri.parse('https://wa.me/$normalized');
    }
    return Uri.parse(
      'https://wa.me/$normalized?text=${Uri.encodeComponent(cleanMessage)}',
    );
  }
}
