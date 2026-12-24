/// Utility for normalizing company names to ensure accurate, deterministic matching
/// across different systems while handling English casing, whitespace, and Arabic orthography.
class CompanyNormalizer {
  CompanyNormalizer._();

  static final RegExp _diacriticsRegex = RegExp(
    r'[\u0617-\u061A\u064B-\u0652\u0670]',
  );

  static final RegExp _tatweelRegex = RegExp(r'\u0640');
  static final RegExp _multipleWhitespaceRegex = RegExp(r'\s+');

  /// Normalizes a company name string:
  /// 1. Trims leading/trailing whitespace.
  /// 2. Collapses consecutive whitespaces to a single space.
  /// 3. Converts Latin characters to lower case.
  /// 4. Removes Arabic diacritics (tashkeel/harakat).
  /// 5. Removes Arabic tatweel (kashida).
  /// 6. Normalizes Alef variations (أ, إ, آ -> ا).
  /// 7. Normalizes Alef Maksura to Yeh (ى -> ي).
  /// 8. Normalizes Ta Marbuta to Ha (ة -> ه).
  static String normalize(String name) {
    if (name.trim().isEmpty) return '';

    String cleaned = name.trim().toLowerCase();

    // Remove Arabic diacritics
    cleaned = cleaned.replaceAll(_diacriticsRegex, '');

    // Remove Tatweel
    cleaned = cleaned.replaceAll(_tatweelRegex, '');

    // Normalize Alef variations
    cleaned = cleaned
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا');

    // Normalize Alef Maksura
    cleaned = cleaned.replaceAll('ى', 'ي');

    // Normalize Ta Marbuta
    cleaned = cleaned.replaceAll('ة', 'ه');

    // Collapse multiple whitespace
    cleaned = cleaned.replaceAll(_multipleWhitespaceRegex, ' ');

    return cleaned.trim();
  }

  /// Compares two company names after normalization.
  static bool areMatching(String name1, String name2) {
    final norm1 = normalize(name1);
    final norm2 = normalize(name2);
    if (norm1.isEmpty || norm2.isEmpty) return false;
    return norm1 == norm2;
  }
}
