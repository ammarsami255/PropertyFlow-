import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/utils/phone_utils.dart';

void main() {
  group('Egyptian Phone Normalization Tests', () {
    test('Standard local 11-digit number with 010', () {
      expect(PhoneUtils.normalizeEgyptianPhone('01012345678'), '201012345678');
      expect(PhoneUtils.isValidEgyptianPhone('01012345678'), isTrue);
    });

    test('International format with plus (+20)', () {
      expect(PhoneUtils.normalizeEgyptianPhone('+201012345678'), '201012345678');
      expect(PhoneUtils.isValidEgyptianPhone('+201012345678'), isTrue);
    });

    test('International format with double zero (0020)', () {
      expect(PhoneUtils.normalizeEgyptianPhone('00201012345678'), '201012345678');
      expect(PhoneUtils.isValidEgyptianPhone('00201012345678'), isTrue);
    });

    test('Standard 12-digit number (201012345678)', () {
      expect(PhoneUtils.normalizeEgyptianPhone('201012345678'), '201012345678');
      expect(PhoneUtils.isValidEgyptianPhone('201012345678'), isTrue);
    });

    test('Egyptian numbers with spaces, dashes, and parentheses', () {
      expect(PhoneUtils.normalizeEgyptianPhone('010-1234-5678'), '201012345678');
      expect(PhoneUtils.normalizeEgyptianPhone('+20 10 1234 5678'), '201012345678');
      expect(PhoneUtils.normalizeEgyptianPhone('(010) 1234 5678'), '201012345678');
      expect(PhoneUtils.normalizeEgyptianPhone('  0020 101-234-5678  '), '201012345678');
    });

    test('All Egyptian mobile operator prefixes (010, 011, 012, 015)', () {
      expect(PhoneUtils.normalizeEgyptianPhone('01099999999'), '201099999999'); // Vodafone
      expect(PhoneUtils.normalizeEgyptianPhone('01199999999'), '201199999999'); // Etisalat
      expect(PhoneUtils.normalizeEgyptianPhone('01299999999'), '201299999999'); // Orange
      expect(PhoneUtils.normalizeEgyptianPhone('01599999999'), '201599999999'); // WE
    });

    test('Invalid numbers are rejected and return null', () {
      expect(PhoneUtils.normalizeEgyptianPhone(''), isNull);
      expect(PhoneUtils.normalizeEgyptianPhone(null), isNull);
      expect(PhoneUtils.normalizeEgyptianPhone('12345'), isNull);
      expect(PhoneUtils.normalizeEgyptianPhone('010123'), isNull); // Too short
      expect(PhoneUtils.normalizeEgyptianPhone('010123456789'), isNull); // Too long
      expect(PhoneUtils.normalizeEgyptianPhone('01312345678'), isNull); // Landline / invalid prefix
      expect(PhoneUtils.normalizeEgyptianPhone('0223456789'), isNull); // Cairo landline
      expect(PhoneUtils.normalizeEgyptianPhone('+12345678901'), isNull); // US number
      expect(PhoneUtils.normalizeEgyptianPhone('abcdefghijk'), isNull); // Non-digit
      expect(PhoneUtils.normalizeEgyptianPhone('0101234567a'), isNull); // Mixed
    });
  });
}
