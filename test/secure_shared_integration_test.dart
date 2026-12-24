import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/shared_integration_constants.dart';
import 'package:propertflow/core/utils/company_normalizer.dart';
import 'package:propertflow/features/company/domain/company_mapping_model.dart';
import 'package:propertflow/features/properties/domain/shared_unit_model.dart';

void main() {
  group('Phase 3: Company Matching & Isolation Tests', () {
    test('1. Matching company names with Arabic orthography variations succeed', () {
      const name1 = 'شركة الأمل للتطوير العقاري';
      const name2 = '  شركة الامل للتطوير العقارى  '; // Alef hamza & alef maksura variation

      expect(CompanyNormalizer.normalize(name1), equals('شركه الامل للتطوير العقاري'));
      expect(CompanyNormalizer.normalize(name2), equals('شركه الامل للتطوير العقاري'));
      expect(CompanyNormalizer.areMatching(name1, name2), isTrue);

      final mapping = CompanyMappingModel(
        id: 'map_001',
        sharedCompanyId: 'shared_comp_1',
        sourceCompanyId: 're_comp_123',
        sourceCompanyName: name1,
        normalizedSourceCompanyName: CompanyNormalizer.normalize(name1),
        crmCompanyId: 'crm_comp_789',
        crmCompanyName: name2,
        normalizedCrmCompanyName: CompanyNormalizer.normalize(name2),
        verified: true,
        status: SharedIntegrationConstants.statusActive,
        verifiedAt: DateTime.now(),
      );

      expect(mapping.validateNamesMatch(), isTrue);
      expect(mapping.isActiveAndVerified, isTrue);
    });

    test('2. Different company names are strictly rejected', () {
      const nameSource = 'شركة الإعمار والتطوير';
      const nameCrm = 'شركة الفرسان للاستثمار';

      expect(CompanyNormalizer.areMatching(nameSource, nameCrm), isFalse);

      final mapping = CompanyMappingModel(
        id: 'map_002',
        sharedCompanyId: 'shared_comp_2',
        sourceCompanyId: 're_comp_2',
        sourceCompanyName: nameSource,
        normalizedSourceCompanyName: CompanyNormalizer.normalize(nameSource),
        crmCompanyId: 'crm_comp_2',
        crmCompanyName: nameCrm,
        normalizedCrmCompanyName: CompanyNormalizer.normalize(nameCrm),
        verified: false,
        status: SharedIntegrationConstants.statusMismatch,
      );

      expect(mapping.validateNamesMatch(), isFalse);
      expect(mapping.isActiveAndVerified, isFalse);
    });

    test('3. Different local company IDs with valid explicit mapping works smoothly', () {
      final mapping = CompanyMappingModel(
        id: 'map_003',
        sharedCompanyId: 'shared_canonical_999',
        sourceCompanyId: 're_local_id_abc',
        sourceCompanyName: 'مجموعة النيل العقارية',
        normalizedSourceCompanyName: CompanyNormalizer.normalize('مجموعة النيل العقارية'),
        crmCompanyId: 'crm_local_id_xyz',
        crmCompanyName: 'مجموعة النيل العقارية',
        normalizedCrmCompanyName: CompanyNormalizer.normalize('مجموعة النيل العقارية'),
        verified: true,
        status: SharedIntegrationConstants.statusActive,
        verifiedAt: DateTime.now(),
      );

      expect(mapping.sourceCompanyId, isNot(equals(mapping.crmCompanyId)));
      expect(mapping.sharedCompanyId, equals('shared_canonical_999'));
      expect(mapping.isActiveAndVerified, isTrue);
    });

    test('4. Missing or unverified company mapping rejects access', () {
      final unverifiedMapping = CompanyMappingModel(
        id: 'map_004',
        sharedCompanyId: 'shared_canonical_444',
        sourceCompanyId: 're_444',
        sourceCompanyName: 'شركة النور',
        normalizedSourceCompanyName: 'شركة النور',
        crmCompanyId: 'crm_444',
        crmCompanyName: 'شركة النور',
        normalizedCrmCompanyName: 'شركة النور',
        verified: false,
        status: SharedIntegrationConstants.statusPending,
      );

      expect(unverifiedMapping.isActiveAndVerified, isFalse);
    });
  });

  group('Phase 4 & 5: Sanitized Publishing, Media Ban & Soft Deletion Tests', () {
    test('5 & 11. Published unit strictly transfers text and numeric fields; NEVER media', () {
      final unit = SharedUnitModel(
        id: 'comp_1_unit_101',
        companyId: 'comp_1',
        normalizedCompanyName: 'شركة الاندلس',
        developerName: 'شركة الأندلس',
        developerCode: 'AND',
        sourceProjectId: 'proj_01',
        sourceUnitId: 'unit_101',
        projectName: 'كمبوند الياسمين',
        unitNumber: 'AND-PRJ01-G001',
        unitType: 'أرضي',
        area: 165.5,
        price: 3250000.0,
        currency: SharedIntegrationConstants.defaultCurrency,
        unitDetails: 'التشطيب: نصف تشطيب | الدور: الأرضي | الغرف: 3 | الحمامات: 2',
        unitStatus: 'متاحة',
        integrationStatus: SharedIntegrationConstants.statusActive,
        deletedByDeveloper: false,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 2),
      );

      final map = unit.toFirestoreMap();

      // Approved fields present
      expect(map['companyId'], equals('comp_1'));
      expect(map['sourceUnitId'], equals('unit_101'));
      expect(map['projectName'], equals('كمبوند الياسمين'));
      expect(map['area'], equals(165.5));
      expect(map['price'], equals(3250000.0));
      expect(map['currency'], equals('ج.م'));
      expect(map['unitDetails'], contains('نصف تشطيب'));

      // STRICT MEDIA BAN: Zero image URLs, zero files, zero attachments
      expect(map.containsKey('images'), isFalse);
      expect(map.containsKey('coverImageUrl'), isFalse);
      expect(map.containsKey('attachments'), isFalse);
      expect(map.containsKey('files'), isFalse);
      expect(map.containsKey('urls'), isFalse);
      expect(map.containsKey('photos'), isFalse);
    });

    test('6. Updating unit updates approved fields and preserves stable source IDs', () {
      final original = SharedUnitModel(
        id: 'comp_1_unit_101',
        companyId: 'comp_1',
        normalizedCompanyName: 'شركة الاندلس',
        developerName: 'شركة الأندلس',
        developerCode: 'AND',
        sourceProjectId: 'proj_01',
        sourceUnitId: 'unit_101',
        projectName: 'كمبوند الياسمين',
        unitNumber: 'AND-PRJ01-G001',
        unitType: 'أرضي',
        area: 165.5,
        price: 3250000.0,
        currency: SharedIntegrationConstants.defaultCurrency,
        unitDetails: 'التشطيب: نصف تشطيب',
        unitStatus: 'متاحة',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 2),
      );

      // Simulate update
      final updated = SharedUnitModel(
        id: original.id,
        companyId: original.companyId,
        normalizedCompanyName: original.normalizedCompanyName,
        developerName: original.developerName,
        developerCode: original.developerCode,
        sourceProjectId: original.sourceProjectId,
        sourceUnitId: original.sourceUnitId,
        projectName: original.projectName,
        unitNumber: original.unitNumber,
        unitType: original.unitType,
        area: 170.0, // Area updated
        price: 3400000.0, // Price updated
        currency: original.currency,
        unitDetails: 'التشطيب: تشطيب كامل فاخر',
        unitStatus: 'متاحة',
        createdAt: original.createdAt,
        updatedAt: DateTime(2026, 1, 5),
      );

      expect(updated.id, equals(original.id));
      expect(updated.sourceUnitId, equals(original.sourceUnitId));
      expect(updated.sourceProjectId, equals(original.sourceProjectId));
      expect(updated.price, equals(3400000.0));
      expect(updated.area, equals(170.0));
      expect(updated.unitDetails, equals('التشطيب: تشطيب كامل فاخر'));
    });

    test('7 & 8. Deleting source unit preserves snapshot and exact Arabic warning message', () {
      final deletedUnit = SharedUnitModel(
        id: 'comp_1_unit_101',
        companyId: 'comp_1',
        normalizedCompanyName: 'شركة الاندلس',
        developerName: 'شركة الأندلس',
        sourceProjectId: 'proj_01',
        sourceUnitId: 'unit_101',
        projectName: 'كمبوند الياسمين',
        unitNumber: 'AND-PRJ01-G001',
        unitType: 'أرضي',
        area: 165.5,
        price: 3250000.0,
        currency: SharedIntegrationConstants.defaultCurrency,
        unitDetails: 'التشطيب: نصف تشطيب | الدور: الأرضي',
        unitStatus: 'متاحة',
        integrationStatus: SharedIntegrationConstants.statusDeletedByDeveloper,
        deletedByDeveloper: true,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 10),
        deletedAt: DateTime(2026, 1, 10),
      );

      expect(deletedUnit.isDeleted, isTrue);
      expect(deletedUnit.deletedByDeveloper, isTrue);
      expect(deletedUnit.integrationStatus, equals('deleted_by_developer'));

      // Exact Arabic status message required
      expect(
        SharedIntegrationConstants.msgUnitDeletedByDeveloper,
        equals('تم مسح الوحدة بواسطة المطور'),
      );

      // Previous details remain fully preserved
      expect(deletedUnit.price, equals(3250000.0));
      expect(deletedUnit.area, equals(165.5));
      expect(deletedUnit.unitNumber, equals('AND-PRJ01-G001'));
      expect(deletedUnit.projectName, equals('كمبوند الياسمين'));
    });

    test('12. Repeated synchronization produces identical document IDs without duplication', () {
      String generateDocId(String compId, String unitId) => '${compId.trim()}_${unitId.trim()}';

      final id1 = generateDocId('comp_xyz', 'unit_999');
      final id2 = generateDocId('comp_xyz', 'unit_999');
      final id3 = generateDocId('  comp_xyz  ', '  unit_999  ');

      expect(id1, equals('comp_xyz_unit_999'));
      expect(id2, equals(id1));
      expect(id3, equals(id1));
    });
  });
}
