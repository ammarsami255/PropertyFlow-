import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/core/utils/phone_utils.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';

void main() {
  group('Duplicate Phone Detection & Registry Tests', () {
    test('Deterministic registry ID generation with normalized phone', () {
      const companyId = 'company_123';
      const rawPhone1 = '01012345678';
      const rawPhone2 = '+201012345678';
      const rawPhone3 = '00201012345678';
      const rawPhone4 = '  201012345678  ';

      final norm1 = PhoneUtils.normalizeEgyptianPhone(rawPhone1)!;
      final norm2 = PhoneUtils.normalizeEgyptianPhone(rawPhone2)!;
      final norm3 = PhoneUtils.normalizeEgyptianPhone(rawPhone3)!;
      final norm4 = PhoneUtils.normalizeEgyptianPhone(rawPhone4)!;

      expect(norm1, '201012345678');
      expect(norm2, '201012345678');
      expect(norm3, '201012345678');
      expect(norm4, '201012345678');

      final regId1 = '${companyId}_$norm1';
      final regId2 = '${companyId}_$norm2';
      final regId3 = '${companyId}_$norm3';
      final regId4 = '${companyId}_$norm4';

      expect(regId1, 'company_123_201012345678');
      expect(regId2, regId1);
      expect(regId3, regId1);
      expect(regId4, regId1);
    });

    test('Cross-company phone coexistence (Company A vs Company B)', () {
      const phone = '01012345678';
      final normalized = PhoneUtils.normalizeEgyptianPhone(phone)!;

      final regA = 'companyA_$normalized';
      final regB = 'companyB_$normalized';

      expect(regA, 'companyA_201012345678');
      expect(regB, 'companyB_201012345678');
      // Must be completely distinct document IDs in Firestore
      expect(regA, isNot(equals(regB)));
    });

    test('Privacy rule: Sales duplicate message does NOT expose owner identity', () {
      // When a sales user encounters a duplicate
      const salesException = DuplicatePhoneException(AppConstants.msgDuplicateSales);

      expect(salesException.message, 'العميل ده متسجل بالفعل');
      expect(salesException.message.contains('عند:'), isFalse);
      expect(salesException.message.contains('Sales'), isFalse);
    });

    test('Admin duplicate message reveals the sales owner name', () {
      // When an admin encounters a duplicate
      const salesOwner = 'أحمد محمود';
      const adminException = DuplicatePhoneException(
        '${AppConstants.msgDuplicateAdminPrefix}$salesOwner',
      );

      expect(adminException.message, 'العميل ده متسجل بالفعل عند: أحمد محمود');
      expect(adminException.message.contains('أحمد محمود'), isTrue);
    });
  });
}
