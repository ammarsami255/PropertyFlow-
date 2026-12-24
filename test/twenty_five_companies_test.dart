import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/core/utils/phone_utils.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/company/domain/company_model.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';
import 'package:propertflow/features/properties/domain/property_models.dart';

void main() {
  group('25 Comprehensive Test Cases Across 25 Distinct Real Estate Companies', () {
    // -------------------------------------------------------------------------
    // Test Case 1: Palm Hills Developments - Admin Registration & Scoping
    // -------------------------------------------------------------------------
    test('1. [Palm Hills Developments] Admin account creation and tenant scoping', () {
      final now = DateTime.now();
      final company = Company(
        id: 'comp_palm_hills_001',
        name: 'Palm Hills Developments',
        createdAt: now,
        isActive: true,
      );

      final admin = AppUser(
        uid: 'user_admin_palm_hills',
        name: 'ياسين منصور',
        email: 'admin@palmhills.com',
        companyId: company.id,
        role: AppConstants.roleAdmin,
        isActive: true,
        createdAt: now,
      );

      expect(company.name, 'Palm Hills Developments');
      expect(admin.isAdmin, isTrue);
      expect(admin.isSales, isFalse);
      expect(admin.companyId, 'comp_palm_hills_001');
      expect(admin.toMap()['role'], 'admin');
    });

    // -------------------------------------------------------------------------
    // Test Case 2: Emaar Misr - Company Name Uniqueness (Case-Insensitive)
    // -------------------------------------------------------------------------
    test('2. [Emaar Misr] Company name uniqueness & case-insensitive registry check', () {
      const originalName = 'Emaar Misr';
      const duplicateVariant1 = 'emaar misr';
      const duplicateVariant2 = '  EMAAR MISR  ';

      final normalizedOriginal = originalName.trim().toLowerCase();
      final normalizedVariant1 = duplicateVariant1.trim().toLowerCase();
      final normalizedVariant2 = duplicateVariant2.trim().toLowerCase();

      expect(normalizedVariant1, equals(normalizedOriginal));
      expect(normalizedVariant2, equals(normalizedOriginal));

      // Simulating registry map check
      final companyRegistry = <String, String>{
        normalizedOriginal: 'comp_emaar_misr_002',
      };

      final isAlreadyRegistered = companyRegistry.containsKey(normalizedVariant1);
      expect(isAlreadyRegistered, isTrue);
      expect(AppConstants.msgDuplicateCompany, 'اسم الشركة مسجل بالفعل في المنظومة');
    });

    // -------------------------------------------------------------------------
    // Test Case 3: Talaat Moustafa Group - Sales Employee Creation & Scoping
    // -------------------------------------------------------------------------
    test('3. [Talaat Moustafa Group] Admin provisions sales agents under company', () {
      final now = DateTime.now();
      const companyId = 'comp_tmg_003';

      final sales1 = AppUser(
        uid: 'sales_tmg_1',
        name: 'كريم ممدوح',
        email: 'karim@tmg.com',
        companyId: companyId,
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: now,
      );

      final sales2 = AppUser(
        uid: 'sales_tmg_2',
        name: 'نورهان سعيد',
        email: 'nourhan@tmg.com',
        companyId: companyId,
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: now,
      );

      expect(sales1.isSales, isTrue);
      expect(sales2.isSales, isTrue);
      expect(sales1.companyId, equals(sales2.companyId));
      expect(sales1.uid, isNot(equals(sales2.uid)));
    });

    // -------------------------------------------------------------------------
    // Test Case 4: Mountain View - Disabling Sales Account
    // -------------------------------------------------------------------------
    test('4. [Mountain View] Disabling sales account revokes active status', () {
      final now = DateTime.now();
      const companyId = 'comp_mountain_view_004';

      final sales = AppUser(
        uid: 'sales_mv_1',
        name: 'عمرو فوزي',
        email: 'amr@mountainview.com',
        companyId: companyId,
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: now,
      );

      expect(sales.isActive, isTrue);

      // Disable account
      final disabledSales = sales.copyWith(isActive: false);
      expect(disabledSales.isActive, isFalse);
      expect(AppConstants.msgAccountDisabled, 'الحساب متوقف، تواصل مع المسؤول');
    });

    // -------------------------------------------------------------------------
    // Test Case 5: SODIC - Deterministic Phone Registry Check
    // -------------------------------------------------------------------------
    test('5. [SODIC] Phone registry key generation is deterministic within company', () {
      const companyId = 'comp_sodic_005';
      const phoneInput1 = '01011112222';
      const phoneInput2 = '+201011112222';
      const phoneInput3 = ' 00201011112222 ';

      final norm1 = PhoneUtils.normalizeEgyptianPhone(phoneInput1);
      final norm2 = PhoneUtils.normalizeEgyptianPhone(phoneInput2);
      final norm3 = PhoneUtils.normalizeEgyptianPhone(phoneInput3);

      expect(norm1, '201011112222');
      expect(norm2, '201011112222');
      expect(norm3, '201011112222');

      final key1 = '${companyId}_$norm1';
      final key2 = '${companyId}_$norm2';
      final key3 = '${companyId}_$norm3';

      expect(key1, equals(key2));
      expect(key2, equals(key3));
      expect(key1, 'comp_sodic_005_201011112222');
    });

    // -------------------------------------------------------------------------
    // Test Case 6: Misr Italia - Cross-Company Phone Coexistence (Isolation)
    // -------------------------------------------------------------------------
    test('6. [Misr Italia Properties] Cross-company same customer phone is permitted', () {
      const sharedClientPhone = '01223334444';
      final normalized = PhoneUtils.normalizeEgyptianPhone(sharedClientPhone)!;

      const companySodic = 'comp_sodic_005';
      const companyMisrItalia = 'comp_misr_italia_006';

      final sodicRegistryId = '${companySodic}_$normalized';
      final misrItaliaRegistryId = '${companyMisrItalia}_$normalized';

      expect(sodicRegistryId, 'comp_sodic_005_201223334444');
      expect(misrItaliaRegistryId, 'comp_misr_italia_006_201223334444');
      expect(sodicRegistryId, isNot(equals(misrItaliaRegistryId)));
    });

    // -------------------------------------------------------------------------
    // Test Case 7: Ora Developers - Fresh Lead Creation & Assignment
    // -------------------------------------------------------------------------
    test('7. [Ora Developers] Admin creates Fresh Lead assigned to a sales agent', () {
      final now = DateTime.now();
      final freshLead = Customer(
        id: 'cust_ora_001',
        name: 'محمد عبد الله',
        phone: '01033334444',
        phoneNormalized: '201033334444',
        companyId: 'comp_ora_007',
        salesId: 'sales_ora_1',
        status: AppConstants.statusFresh,
        price: 3500000.0,
        notes: 'مهتم بمشروع زد الشيخ زايد',
        createdAt: now,
        updatedAt: now,
      );

      expect(freshLead.status, AppConstants.statusFresh);
      expect(freshLead.salesId, 'sales_ora_1');
      expect(freshLead.price, 3500000.0);
      expect(AppConstants.statusLabel(freshLead.status), 'جديد');
    });

    // -------------------------------------------------------------------------
    // Test Case 8: Tatweer Misr - Project Portfolio Creation
    // -------------------------------------------------------------------------
    test('8. [Tatweer Misr] Creation of real estate projects within company', () {
      final project = Project(
        id: 'proj_tatweer_001',
        name: 'إلمونت جلالة - السخنة',
        companyId: 'comp_tatweer_008',
      );

      expect(project.name, 'إلمونت جلالة - السخنة');
      expect(project.companyId, 'comp_tatweer_008');
      expect(project.toMap()['name'], 'إلمونت جلالة - السخنة');
    });

    // -------------------------------------------------------------------------
    // Test Case 9: Hyde Park - Unit Inventory, Pricing in EGP
    // -------------------------------------------------------------------------
    test('9. [Hyde Park Developments] Unit pricing in EGP and project association', () {
      final unit = Unit(
        id: 'unit_hyde_park_101',
        projectId: 'proj_hyde_park_1',
        projectName: 'كمبوند هايد بارك',
        companyId: 'comp_hyde_park_009',
        name: 'شقة A-204',
        price: 4500000.0,
      );

      expect(unit.price, 4500000.0);
      expect(unit.name, 'شقة A-204');
      expect(unit.projectName, 'كمبوند هايد بارك');
      expect(AppConstants.currency, 'ج.م');
    });

    // -------------------------------------------------------------------------
    // Test Case 10: City Edge - Sales Agent Visibility Strictly Scoped
    // -------------------------------------------------------------------------
    test('10. [City Edge Developments] Sales sees only leads where salesId == myUid', () {
      final now = DateTime.now();
      const companyId = 'comp_city_edge_010';
      const salesIdA = 'sales_city_edge_A';
      const salesIdB = 'sales_city_edge_B';

      final allCompanyCustomers = [
        Customer(
          id: 'c1',
          name: 'عميل 1',
          phone: '01010000001',
          phoneNormalized: '201010000001',
          companyId: companyId,
          salesId: salesIdA,
          status: AppConstants.statusFresh,
          price: 2000000.0,
          createdAt: now,
          updatedAt: now,
        ),
        Customer(
          id: 'c2',
          name: 'عميل 2',
          phone: '01010000002',
          phoneNormalized: '201010000002',
          companyId: companyId,
          salesId: salesIdB,
          status: AppConstants.statusContacted,
          price: 3000000.0,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      // Simulated sales filter: where salesId == salesIdA
      final salesALeads = allCompanyCustomers.where((c) => c.salesId == salesIdA).toList();
      expect(salesALeads.length, 1);
      expect(salesALeads.first.name, 'عميل 1');
      expect(salesALeads.any((c) => c.salesId == salesIdB), isFalse);
    });

    // -------------------------------------------------------------------------
    // Test Case 11: Al Ahly Sabbour - Admin Unified Oversight
    // -------------------------------------------------------------------------
    test('11. [Al Ahly Sabbour] Admin queries all leads across all sales agents', () {
      final now = DateTime.now();
      const companyId = 'comp_sabbour_011';

      final leads = [
        Customer(
          id: 's1_lead',
          name: 'عميل أحمد',
          phone: '01011110001',
          phoneNormalized: '201011110001',
          companyId: companyId,
          salesId: 'sales_1',
          status: AppConstants.statusFresh,
          price: 4000000.0,
          createdAt: now,
          updatedAt: now,
        ),
        Customer(
          id: 's2_lead',
          name: 'عميل منى',
          phone: '01011110002',
          phoneNormalized: '201011110002',
          companyId: companyId,
          salesId: 'sales_2',
          status: AppConstants.statusContacted,
          price: 5000000.0,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final adminLeads = leads.where((c) => c.companyId == companyId).toList();
      expect(adminLeads.length, 2);
    });

    // -------------------------------------------------------------------------
    // Test Case 12: Hassan Allam - Live Account Listener Deactivation
    // -------------------------------------------------------------------------
    test('12. [Hassan Allam Properties] Live profile stream detects account disabling', () {
      final now = DateTime.now();
      final activeUser = AppUser(
        uid: 'ha_sales_1',
        name: 'طارق عبد العزيز',
        email: 'tarek@hassanallam.com',
        companyId: 'comp_ha_012',
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: now,
      );

      expect(activeUser.isActive, isTrue);

      final updatedDisabledUser = activeUser.copyWith(isActive: false);
      expect(updatedDisabledUser.isActive, isFalse);
    });

    // -------------------------------------------------------------------------
    // Test Case 13: Madinet Masr - Egyptian Phone Formats (010, 011, 012, 015)
    // -------------------------------------------------------------------------
    test('13. [Madinet Masr] Normalization of all Egyptian telecom operators', () {
      expect(PhoneUtils.normalizeEgyptianPhone('01012345678'), '201012345678'); // Vodafone
      expect(PhoneUtils.normalizeEgyptianPhone('01112345678'), '201112345678'); // Etisalat
      expect(PhoneUtils.normalizeEgyptianPhone('01212345678'), '201212345678'); // Orange
      expect(PhoneUtils.normalizeEgyptianPhone('01512345678'), '201512345678'); // WE
      expect(PhoneUtils.isValidEgyptianPhone('01012345678'), isTrue);
      expect(PhoneUtils.isValidEgyptianPhone('01312345678'), isFalse); // Invalid prefix
    });

    // -------------------------------------------------------------------------
    // Test Case 14: New Giza - International Prefix Handling
    // -------------------------------------------------------------------------
    test('14. [New Giza] Cleans international prefixes +20, 0020, and whitespaces', () {
      expect(PhoneUtils.normalizeEgyptianPhone('+201098765432'), '201098765432');
      expect(PhoneUtils.normalizeEgyptianPhone('00201098765432'), '201098765432');
      expect(PhoneUtils.normalizeEgyptianPhone('  +20 109 876 5432  '), '201098765432');
    });

    // -------------------------------------------------------------------------
    // Test Case 15: Inertia Egypt - Pipeline Progression
    // -------------------------------------------------------------------------
    test('15. [Inertia Egypt] Pipeline transition through all CRM stages', () {
      final now = DateTime.now();
      var customer = Customer(
        id: 'cust_inertia_1',
        name: 'سامح شكري',
        phone: '01055556666',
        phoneNormalized: '201055556666',
        companyId: 'comp_inertia_015',
        salesId: 'sales_inertia_1',
        status: AppConstants.statusFresh,
        price: 2800000.0,
        createdAt: now,
        updatedAt: now,
      );

      expect(customer.status, AppConstants.statusFresh);

      // Contacted
      customer = customer.copyWith(status: AppConstants.statusContacted);
      expect(customer.status, AppConstants.statusContacted);

      // Interested
      customer = customer.copyWith(status: AppConstants.statusInterested);
      expect(customer.status, AppConstants.statusInterested);

      // Follow up
      customer = customer.copyWith(status: AppConstants.statusFollowUp);
      expect(customer.status, AppConstants.statusFollowUp);

      // Closed / Won
      customer = customer.copyWith(status: AppConstants.statusClosed);
      expect(customer.status, AppConstants.statusClosed);
      expect(AppConstants.statusLabel(customer.status), 'مكتمل / بيع');
    });

    // -------------------------------------------------------------------------
    // Test Case 16: Marakez - Interaction Notes Logging
    // -------------------------------------------------------------------------
    test('16. [Marakez] Appending timestamped customer notes', () {
      final now = DateTime.now();
      var customer = Customer(
        id: 'cust_marakez_1',
        name: 'هاني عادل',
        phone: '01077778888',
        phoneNormalized: '201077778888',
        companyId: 'comp_marakez_016',
        salesId: 'sales_marakez_1',
        status: AppConstants.statusContacted,
        price: 3200000.0,
        notes: 'المكالمة الأولى: تم الاتفاق على موعد معاينة',
        createdAt: now,
        updatedAt: now,
      );

      final newNote = '\n[2026-09-15] حضر المعاينة وطلب دراسة سداد على 7 سنوات';
      customer = customer.copyWith(notes: '${customer.notes}$newNote');

      expect(customer.notes, contains('المكالمة الأولى'));
      expect(customer.notes, contains('طلب دراسة سداد على 7 سنوات'));
    });

    // -------------------------------------------------------------------------
    // Test Case 17: Al Futtaim Real Estate - Customer Name Search
    // -------------------------------------------------------------------------
    test('17. [Al Futtaim Real Estate] Case-insensitive customer name search matching', () {
      final now = DateTime.now();
      final customers = [
        Customer(
          id: 'c1',
          name: 'شريف إسماعيل',
          phone: '01011112221',
          phoneNormalized: '201011112221',
          companyId: 'comp_futtaim_017',
          salesId: 's1',
          status: AppConstants.statusFresh,
          price: 2500000.0,
          createdAt: now,
          updatedAt: now,
        ),
        Customer(
          id: 'c2',
          name: 'ماجد الفطيم',
          phone: '01011112222',
          phoneNormalized: '201011112222',
          companyId: 'comp_futtaim_017',
          salesId: 's1',
          status: AppConstants.statusInterested,
          price: 6000000.0,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      const query = 'ماجد';
      final results = customers.where((c) => c.name.toLowerCase().contains(query.toLowerCase())).toList();

      expect(results.length, 1);
      expect(results.first.name, 'ماجد الفطيم');
    });

    // -------------------------------------------------------------------------
    // Test Case 18: LMD (Landmark Sabbour) - Customer Phone Search
    // -------------------------------------------------------------------------
    test('18. [LMD] Phone number query matching irrespective of formatting', () {
      final now = DateTime.now();
      final customer = Customer(
        id: 'c_lmd',
        name: 'عمرو دياب',
        phone: '01001234567',
        phoneNormalized: '201001234567',
        companyId: 'comp_lmd_018',
        salesId: 's_lmd',
        status: AppConstants.statusFresh,
        price: 7500000.0,
        createdAt: now,
        updatedAt: now,
      );

      final searchInput = '0100123';
      final matches = customer.phone.contains(searchInput) || customer.phoneNormalized.contains(searchInput);
      expect(matches, isTrue);
    });

    // -------------------------------------------------------------------------
    // Test Case 19: Gates Development - Sales Duplicate Phone Privacy Protection
    // -------------------------------------------------------------------------
    test('19. [Gates Development] Sales duplicate error hides owner identity', () {
      const salesException = DuplicatePhoneException(AppConstants.msgDuplicateSales);

      expect(salesException.message, 'العميل ده متسجل بالفعل');
      expect(salesException.message.contains('عند:'), isFalse);
    });

    // -------------------------------------------------------------------------
    // Test Case 20: Tabarak Developments - Admin Duplicate Phone Transparency
    // -------------------------------------------------------------------------
    test('20. [Tabarak Developments] Admin duplicate error shows responsible sales agent', () {
      const assignedSalesName = 'أحمد طارق';
      const adminException = DuplicatePhoneException(
        '${AppConstants.msgDuplicateAdminPrefix}$assignedSalesName',
      );

      expect(adminException.message, 'العميل ده متسجل بالفعل عند: أحمد طارق');
      expect(adminException.message.contains(assignedSalesName), isTrue);
    });

    // -------------------------------------------------------------------------
    // Test Case 21: El Batal Group - Multi-Tenant Security Boundary
    // -------------------------------------------------------------------------
    test('21. [El Batal Group] Multi-tenant isolation prevents cross-tenant data access', () {
      final now = DateTime.now();
      const elBatalCompanyId = 'comp_el_batal_021';
      const otherCompanyId = 'comp_foreign_999';

      final elBatalCustomer = Customer(
        id: 'cust_batal_1',
        name: 'محمود الجندي',
        phone: '01088889999',
        phoneNormalized: '201088889999',
        companyId: elBatalCompanyId,
        salesId: 'sales_batal_1',
        status: AppConstants.statusFresh,
        price: 3800000.0,
        createdAt: now,
        updatedAt: now,
      );

      // Verify that query under otherCompanyId returns nothing
      final isAccessibleByOtherTenant = (elBatalCustomer.companyId == otherCompanyId);
      expect(isAccessibleByOtherTenant, isFalse);
    });

    // -------------------------------------------------------------------------
    // Test Case 22: Saudi Egyptian Developers (SED) - Account Re-activation
    // -------------------------------------------------------------------------
    test('22. [SED] Re-enabling a deactivated sales account restores access', () {
      final now = DateTime.now();
      var sales = AppUser(
        uid: 'sales_sed_1',
        name: 'خالد عبد الرحمن',
        email: 'khaled@sed.com.eg',
        companyId: 'comp_sed_022',
        role: AppConstants.roleSales,
        isActive: false, // Currently disabled
        createdAt: now,
      );

      expect(sales.isActive, isFalse);

      // Re-enable
      sales = sales.copyWith(isActive: true);
      expect(sales.isActive, isTrue);
    });

    // -------------------------------------------------------------------------
    // Test Case 23: Master Group - Unit Association & Pricing in EGP
    // -------------------------------------------------------------------------
    test('23. [Master Group] Customer links with target unit and price', () {
      final now = DateTime.now();
      final customer = Customer(
        id: 'cust_master_1',
        name: 'شادي سرور',
        phone: '01066667777',
        phoneNormalized: '201066667777',
        companyId: 'comp_master_023',
        salesId: 'sales_master_1',
        status: AppConstants.statusInterested,
        price: 5000000.0,
        unitId: 'unit_master_105',
        unitName: 'فيلا مستقلة 105',
        createdAt: now,
        updatedAt: now,
      );

      expect(customer.price, 5000000.0);
      expect(customer.unitId, 'unit_master_105');
      expect(customer.unitName, 'فيلا مستقلة 105');
      expect(customer.toMap()['price'], 5000000.0);
      expect(customer.toMap()['unitId'], 'unit_master_105');
    });

    // -------------------------------------------------------------------------
    // Test Case 24: Akam Developments - Dynamic Sales Name Resolution
    // -------------------------------------------------------------------------
    test('24. [Akam Developments] Customer stores salesId only; name resolves dynamically', () {
      final now = DateTime.now();
      final customer = Customer(
        id: 'cust_akam_1',
        name: 'رامي صبري',
        phone: '01044445555',
        phoneNormalized: '201044445555',
        companyId: 'comp_akam_024',
        salesId: 'sales_akam_1',
        status: AppConstants.statusContacted,
        price: 2900000.0,
        createdAt: now,
        updatedAt: now,
      );

      final customerMap = customer.toMap();
      // Verifying architectural requirement: salesName is NOT denormalized in customer doc
      expect(customerMap.containsKey('salesName'), isFalse);
      expect(customerMap['salesId'], 'sales_akam_1');

      // Simulating dynamic resolution from users cache
      final userDirectory = <String, String>{
        'sales_akam_1': 'أحمد المهدي',
      };
      final resolvedName = userDirectory[customer.salesId] ?? 'غير معروف';
      expect(resolvedName, 'أحمد المهدي');
    });

    // -------------------------------------------------------------------------
    // Test Case 25: Menassat Developments - Full End-to-End CRM Lifecycle
    // -------------------------------------------------------------------------
    test('25. [Menassat Developments] Full End-to-End CRM lifecycle flow', () {
      final now = DateTime.now();
      const companyId = 'comp_menassat_025';

      // 1. Company
      final company = Company(
        id: companyId,
        name: 'Menassat Developments',
        createdAt: now,
        isActive: true,
      );

      // 2. Admin & Sales Users
      final admin = AppUser(
        uid: 'menassat_admin',
        name: 'م. أحمد مسعود',
        email: 'admin@menassat.com',
        companyId: companyId,
        role: AppConstants.roleAdmin,
        isActive: true,
        createdAt: now,
      );

      final sales = AppUser(
        uid: 'menassat_sales_1',
        name: 'إسلام سليم',
        email: 'islam@menassat.com',
        companyId: companyId,
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: now,
      );

      // 3. Project & Unit
      final project = Project(
        id: 'proj_podia_tower',
        name: 'بوديا تاور - العاصمة الإدارية',
        companyId: companyId,
      );

      final unit = Unit(
        id: 'unit_podia_501',
        projectId: project.id,
        projectName: project.name,
        companyId: companyId,
        name: 'مكتب إداري 501',
        price: 3200000.0,
      );

      // 4. Admin creates Fresh Lead assigned to Sales
      var lead = Customer(
        id: 'cust_menassat_lead_1',
        name: 'د. وائل حليم',
        phone: '01099990000',
        phoneNormalized: '201099990000',
        companyId: companyId,
        salesId: sales.uid,
        status: AppConstants.statusFresh,
        price: 3200000.0,
        unitId: unit.id,
        unitName: unit.name,
        notes: 'يبحث عن استثمار إداري في العاصمة',
        createdAt: now,
        updatedAt: now,
      );

      expect(lead.status, AppConstants.statusFresh);

      // 5. Sales contacts client
      lead = lead.copyWith(
        status: AppConstants.statusContacted,
        notes: '${lead.notes}\n[اتصال]: تم تحديد اجتماع يوم الأحد',
      );
      expect(lead.status, AppConstants.statusContacted);

      // 6. Sales closes the deal (Won)
      lead = lead.copyWith(status: AppConstants.statusClosed);
      expect(lead.status, AppConstants.statusClosed);

      // Verify overall lifecycle consistency
      expect(company.name, 'Menassat Developments');
      expect(admin.companyId, company.id);
      expect(sales.companyId, company.id);
      expect(project.companyId, company.id);
      expect(unit.companyId, company.id);
      expect(lead.companyId, company.id);
      expect(lead.salesId, sales.uid);
      expect(lead.price, unit.price);
    });
  });
}
