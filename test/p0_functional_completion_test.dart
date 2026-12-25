import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/core/constants/shared_integration_constants.dart';
import 'package:propertflow/features/auth/data/auth_repository.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/auth/presentation/login_screen.dart';
import 'package:propertflow/features/company/domain/company_mapping_model.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';
import 'package:propertflow/features/customers/domain/customer_activity_model.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';
import 'package:propertflow/features/customers/presentation/customer_details_screen.dart';
import 'package:propertflow/features/dashboard/presentation/admin_dashboard.dart';
import 'package:propertflow/features/dashboard/presentation/sales_dashboard.dart';
import 'package:propertflow/features/notifications/data/notification_repository.dart';
import 'package:propertflow/features/notifications/domain/app_notification_model.dart';
import 'package:propertflow/features/properties/data/property_repository.dart';
import 'package:propertflow/features/properties/data/shared_property_repository.dart';
import 'package:propertflow/features/properties/domain/property_models.dart';
import 'package:propertflow/features/properties/domain/shared_unit_model.dart';
import 'package:propertflow/features/properties/presentation/properties_screen.dart';

class _FakeAuthRepository extends Fake implements AuthRepository {
  final List<String> resetEmails = [];
  Object? nextResetError;

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    resetEmails.add(email);
    if (nextResetError != null) throw nextResetError!;
  }
}

class _FakeCustomerRepository extends Fake implements CustomerRepository {
  @override
  Future<String?> resolveSalesName(String salesId) async {
    if (salesId == 'sales_1') return 'أحمد علي';
    if (salesId == 'admin_1') return 'سارة المدير';
    return null;
  }
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  final now = DateTime(2026, 12, 25, 12, 0);

  final adminUser = AppUser(
    uid: 'admin_1',
    name: 'سارة المدير',
    email: 'admin@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleAdmin,
    isActive: true,
    createdAt: now.subtract(const Duration(days: 30)),
  );

  final salesUser = AppUser(
    uid: 'sales_1',
    name: 'أحمد علي',
    email: 'sales@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: now.subtract(const Duration(days: 20)),
  );

  final verifiedMapping = CompanyMappingModel(
    id: 'map_1',
    sharedCompanyId: 'shared_comp_1',
    sourceCompanyId: 'src_comp_1',
    sourceCompanyName: 'شركة النخيل للتطوير',
    normalizedSourceCompanyName: 'النخيل',
    crmCompanyId: 'comp_1',
    crmCompanyName: 'شركة النخيل للتسويق',
    normalizedCrmCompanyName: 'النخيل',
    verified: true,
    status: SharedIntegrationConstants.statusActive,
    verifiedAt: now,
  );

  final localProject = const Project(
    id: 'local_proj_1',
    companyId: 'comp_1',
    name: 'مشروع الشركة المحلي',
  );

  final localUnit = const Unit(
    id: 'local_unit_1',
    companyId: 'comp_1',
    projectId: 'local_proj_1',
    projectName: 'مشروع الشركة المحلي',
    name: 'شقة 101',
    price: 2500000,
  );

  final activeSharedUnit = SharedUnitModel(
    id: 'shared_comp_1_u_1',
    companyId: 'shared_comp_1',
    normalizedCompanyName: 'النخيل',
    developerName: 'مطور النخيل',
    sourceProjectId: 'dev_proj_1',
    sourceUnitId: 'dev_unit_1',
    projectName: 'بالم فيو',
    unitNumber: 'A-12',
    unitType: 'شقة',
    area: 145,
    price: 4200000,
    unitDetails: '3 غرف - بحري',
    unitStatus: 'متاحة',
    createdAt: now,
    updatedAt: now,
  );

  final activeSharedUnitSameProject = SharedUnitModel(
    id: 'shared_comp_1_u_2',
    companyId: 'shared_comp_1',
    normalizedCompanyName: 'النخيل',
    developerName: 'مطور النخيل',
    sourceProjectId: 'dev_proj_1',
    sourceUnitId: 'dev_unit_2',
    projectName: 'بالم فيو',
    unitNumber: 'A-14',
    unitType: 'دوبلكس',
    area: 220,
    price: 6500000,
    unitDetails: 'دور أرضي بحديقة',
    unitStatus: 'محجوزة',
    createdAt: now,
    updatedAt: now,
  );

  final deletedSharedUnit = SharedUnitModel(
    id: 'shared_comp_1_u_del',
    companyId: 'shared_comp_1',
    normalizedCompanyName: 'النخيل',
    developerName: 'مطور النخيل',
    sourceProjectId: 'dev_proj_2',
    sourceUnitId: 'dev_unit_del',
    projectName: 'جرين تاون',
    unitNumber: 'V-9',
    unitType: 'فيلا',
    area: 310,
    price: 9800000,
    unitDetails: 'فيلا مستقلة',
    unitStatus: 'متاحة',
    integrationStatus: SharedIntegrationConstants.statusDeletedByDeveloper,
    deletedByDeveloper: true,
    createdAt: now,
    updatedAt: now,
    deletedAt: now,
  );

  Customer makeCustomer({
    required String id,
    String name = 'عميل تجريبي',
    String salesId = 'sales_1',
    String? projectId,
    String? projectName,
    String? unitId,
    String? unitName,
  }) {
    return Customer(
      id: id,
      companyId: 'comp_1',
      name: name,
      phone: '01012345678',
      phoneNormalized: '201012345678',
      salesId: salesId,
      status: AppConstants.statusFresh,
      projectId: projectId,
      projectName: projectName,
      unitId: unitId,
      unitName: unitName,
      price: 4200000,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('Task 1: Sales Read-Only Projects & Units', () {
    testWidgets(
      'PropertiesScreen hides create buttons for sales and shows area, status, and deleted notice',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(salesUser),
              ),
              verifiedCompanyMappingProvider.overrideWith(
                (ref) async => verifiedMapping,
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream.value([activeSharedUnit, deletedSharedUnit]),
              ),
              projectsProvider.overrideWith(
                (ref) => Stream.value([localProject]),
              ),
              allUnitsProvider.overrideWith(
                (ref) => Stream.value([localUnit]),
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: PropertiesScreen(readOnly: true),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('عرض فقط'), findsOneWidget);
        expect(find.text('إضافة مشروع محلي'), findsNothing);
        expect(find.text('إضافة وحدة محلية'), findsNothing);
        expect(find.text('بالم فيو'), findsOneWidget);
        expect(find.text('145.0 م²'), findsOneWidget);
        expect(find.text('متاحة'), findsOneWidget);
        expect(
          find.text(SharedIntegrationConstants.msgUnitDeletedByDeveloper),
          findsOneWidget,
        );

        await tester.tap(find.text('الوحدات الداخلية (النظام المحلي)'));
        await tester.pumpAndSettle();

        expect(find.text('مشروع الشركة المحلي'), findsOneWidget);
        expect(find.text('شقة 101'), findsOneWidget);
        expect(find.text('إضافة مشروع محلي'), findsNothing);
        expect(find.text('إضافة وحدة محلية'), findsNothing);
      },
    );

    testWidgets(
      'SalesDashboard opens read-only Projects & Units view on mobile without overflow',
      (tester) async {
        _setViewport(tester, const Size(375, 812));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(salesUser),
              ),
              salesCustomersProvider.overrideWith(
                (ref) => Stream.value([makeCustomer(id: 'c_1')]),
              ),
              rawNotificationsProvider.overrideWith(
                (ref) => Stream.value(<AppNotification>[]),
              ),
              verifiedCompanyMappingProvider.overrideWith(
                (ref) async => verifiedMapping,
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream.value([activeSharedUnit]),
              ),
              projectsProvider.overrideWith(
                (ref) => Stream.value([localProject]),
              ),
              allUnitsProvider.overrideWith(
                (ref) => Stream.value([localUnit]),
              ),
            ],
            child: const MaterialApp(home: SalesDashboard()),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final toggleBtn = find.text('المشاريع والوحدات');
        expect(toggleBtn, findsOneWidget);

        await tester.ensureVisible(toggleBtn);
        await tester.tap(toggleBtn);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('عرض فقط'), findsOneWidget);
        expect(find.text('بالم فيو'), findsOneWidget);
        expect(find.text('إضافة مشروع محلي'), findsNothing);
        expect(find.text('إضافة وحدة محلية'), findsNothing);
      },
    );

    testWidgets(
      'SalesDashboard keeps Projects & Units accessible while customers are loading and on error',
      (tester) async {
        _setViewport(tester, const Size(375, 812));
        final pendingCustomers = StreamController<List<Customer>>();
        addTearDown(pendingCustomers.close);

        // Loading state
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('sales_loading_case'),
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(salesUser),
              ),
              salesCustomersProvider.overrideWith(
                (ref) => pendingCustomers.stream,
              ),
              rawNotificationsProvider.overrideWith(
                (ref) => Stream.value(<AppNotification>[]),
              ),
              verifiedCompanyMappingProvider.overrideWith(
                (ref) async => verifiedMapping,
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream.value([activeSharedUnit]),
              ),
              projectsProvider.overrideWith(
                (ref) => Stream.value([localProject]),
              ),
              allUnitsProvider.overrideWith(
                (ref) => Stream.value([localUnit]),
              ),
            ],
            child: const MaterialApp(home: SalesDashboard()),
          ),
        );
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('المشاريع والوحدات'), findsOneWidget);

        await tester.tap(find.text('المشاريع والوحدات'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('عرض فقط'), findsOneWidget);
        expect(find.text('بالم فيو'), findsOneWidget);

        // Error state
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('sales_error_case'),
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(salesUser),
              ),
              salesCustomersProvider.overrideWith(
                (ref) => Stream<List<Customer>>.error('load-failed'),
              ),
              rawNotificationsProvider.overrideWith(
                (ref) => Stream.value(<AppNotification>[]),
              ),
              verifiedCompanyMappingProvider.overrideWith(
                (ref) async => verifiedMapping,
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream.value([activeSharedUnit]),
              ),
              projectsProvider.overrideWith(
                (ref) => Stream.value([localProject]),
              ),
              allUnitsProvider.overrideWith(
                (ref) => Stream.value([localUnit]),
              ),
            ],
            child: const MaterialApp(home: SalesDashboard()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('حدث خطأ في جلب البيانات'), findsOneWidget);
        expect(find.text('المشاريع والوحدات'), findsOneWidget);

        await tester.tap(find.text('المشاريع والوحدات'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('عرض فقط'), findsOneWidget);
        expect(find.text('بالم فيو'), findsOneWidget);
      },
    );
  });

  group('Task 2: Deleted Unit Notification in CustomerDetailsScreen', () {
    testWidgets(
      'Displays exact Arabic message when customer references a unit deleted by developer',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));
        final customer = makeCustomer(
          id: 'c_del',
          name: 'محمود علي',
          projectId: 'dev_proj_2',
          projectName: 'جرين تاون',
          unitId: 'dev_unit_del',
          unitName: 'مطور النخيل - V-9 (فيلا)',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(salesUser),
              ),
              customerRepositoryProvider.overrideWithValue(
                _FakeCustomerRepository(),
              ),
              customerByIdProvider('c_del').overrideWith(
                (ref) => Stream.value(customer),
              ),
              customerActivitiesProvider('c_del').overrideWith(
                (ref) => Stream.value(<CustomerActivity>[]),
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream.value([activeSharedUnit, deletedSharedUnit]),
              ),
            ],
            child: MaterialApp(home: CustomerDetailsScreen(customer: customer)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('تم مسح الوحدة بواسطة المطور'), findsOneWidget);
        expect(find.text('جرين تاون'), findsOneWidget);
        expect(find.text('مطور النخيل - V-9 (فيلا)'), findsOneWidget);
        expect(find.text('محمود علي'), findsWidgets);
      },
    );

    testWidgets(
      'Detects deleted unit when projectId is absent even if an active unit with same sourceUnitId appears first',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));
        final activeCollisionUnit = SharedUnitModel(
          id: 'shared_comp_1_u_active_dup',
          companyId: 'shared_comp_1',
          normalizedCompanyName: 'النخيل',
          developerName: 'مطور آخر',
          sourceProjectId: 'dev_proj_other',
          sourceUnitId: 'shared_dup_unit_id',
          projectName: 'مشروع نشط',
          unitNumber: 'U-1',
          unitType: 'شقة',
          area: 120,
          price: 3000000,
          unitDetails: '',
          unitStatus: 'متاحة',
          createdAt: now,
          updatedAt: now,
        );
        final deletedCollisionUnit = SharedUnitModel(
          id: 'shared_comp_1_u_deleted_dup',
          companyId: 'shared_comp_1',
          normalizedCompanyName: 'النخيل',
          developerName: 'مطور النخيل',
          sourceProjectId: 'dev_proj_deleted',
          sourceUnitId: 'shared_dup_unit_id',
          projectName: 'مشروع محذوف',
          unitNumber: 'U-1',
          unitType: 'شقة',
          area: 120,
          price: 3000000,
          unitDetails: '',
          unitStatus: 'متاحة',
          integrationStatus: SharedIntegrationConstants.statusDeletedByDeveloper,
          deletedByDeveloper: true,
          createdAt: now,
          updatedAt: now,
          deletedAt: now,
        );
        final customer = makeCustomer(
          id: 'c_no_proj',
          name: 'عميل بدون مشروع',
          projectId: null,
          unitId: 'shared_dup_unit_id',
          unitName: 'U-1',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(salesUser),
              ),
              customerRepositoryProvider.overrideWithValue(
                _FakeCustomerRepository(),
              ),
              customerByIdProvider('c_no_proj').overrideWith(
                (ref) => Stream.value(customer),
              ),
              customerActivitiesProvider('c_no_proj').overrideWith(
                (ref) => Stream.value(<CustomerActivity>[]),
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream.value([
                  activeCollisionUnit,
                  deletedCollisionUnit,
                ]),
              ),
            ],
            child: MaterialApp(home: CustomerDetailsScreen(customer: customer)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('تم مسح الوحدة بواسطة المطور'), findsOneWidget);
      },
    );

    testWidgets(
      'Does not show deleted warning or crash for missing unit, mismatched project, error, or manual entry',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));

        final cases = [
          (
            label: 'manual entry without unitId',
            customer: makeCustomer(
              id: 'c_manual',
              projectName: 'مشروع يدوي',
              unitName: 'وحدة يدوية',
            ),
            unitsAsync: Stream.value([deletedSharedUnit]),
          ),
          (
            label: 'mismatched projectId with same unitId',
            customer: makeCustomer(
              id: 'c_mismatch',
              projectId: 'other_proj',
              unitId: 'dev_unit_del',
              unitName: 'وحدة مختلفة',
            ),
            unitsAsync: Stream.value([deletedSharedUnit]),
          ),
          (
            label: 'missing unit reference',
            customer: makeCustomer(
              id: 'c_missing',
              projectId: 'unknown_proj',
              unitId: 'unknown_unit',
              unitName: 'وحدة قديمة',
            ),
            unitsAsync: Stream.value([activeSharedUnit, deletedSharedUnit]),
          ),
          (
            label: 'shared stream error',
            customer: makeCustomer(
              id: 'c_err',
              projectId: 'dev_proj_2',
              unitId: 'dev_unit_del',
              unitName: 'V-9',
            ),
            unitsAsync: Stream<List<SharedUnitModel>>.error('network-error'),
          ),
        ];

        for (final tc in cases) {
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey(tc.label),
              overrides: [
                currentUserProfileProvider.overrideWith(
                  (ref) => Stream.value(salesUser),
                ),
                customerRepositoryProvider.overrideWithValue(
                  _FakeCustomerRepository(),
                ),
                customerByIdProvider(tc.customer.id).overrideWith(
                  (ref) => Stream.value(tc.customer),
                ),
                customerActivitiesProvider(tc.customer.id).overrideWith(
                  (ref) => Stream.value(<CustomerActivity>[]),
                ),
                sharedUnitsStreamProvider.overrideWith((ref) => tc.unitsAsync),
              ],
              child: MaterialApp(
                home: CustomerDetailsScreen(customer: tc.customer),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull, reason: tc.label);
          expect(
            find.text('تم مسح الوحدة بواسطة المطور'),
            findsNothing,
            reason: tc.label,
          );
        }
      },
    );
  });

  group('Task 3: AdminDashboard Project Filter', () {
    testWidgets(
      'Merges local and synced developer projects without duplicates and filters customers',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));

        final custLocal = makeCustomer(
          id: 'c_local',
          name: 'عميل محلي',
          projectId: 'local_proj_1',
          projectName: 'مشروع الشركة المحلي',
        );
        final custSynced = makeCustomer(
          id: 'c_synced',
          name: 'عميل المطور',
          projectId: 'dev_proj_1',
          projectName: 'بالم فيو',
          unitId: 'dev_unit_1',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(adminUser),
              ),
              adminCustomersProvider.overrideWith(
                (ref) => Stream.value([custLocal, custSynced]),
              ),
              adminSalesListProvider.overrideWith(
                (ref) => Stream.value([salesUser]),
              ),
              rawNotificationsProvider.overrideWith(
                (ref) => Stream.value(<AppNotification>[]),
              ),
              projectsProvider.overrideWith(
                (ref) => Stream.value([localProject]),
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream.value([
                  activeSharedUnit,
                  activeSharedUnitSameProject,
                  deletedSharedUnit,
                ]),
              ),
            ],
            child: const MaterialApp(home: AdminDashboard()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('عميل محلي'), findsOneWidget);
        expect(find.text('عميل المطور'), findsOneWidget);

        // Open Project filter dropdown
        final projectDropdown = find.widgetWithText(
          DropdownButtonFormField<String>,
          'المشروع',
        );
        await tester.ensureVisible(projectDropdown);
        await tester.tap(projectDropdown);
        await tester.pumpAndSettle();

        // Synced project appears exactly once despite 2 units sharing dev_proj_1
        expect(find.text('بالم فيو (مطور النخيل)'), findsOneWidget);
        expect(find.text('مشروع الشركة المحلي'), findsOneWidget);
        expect(find.text('جرين تاون (مطور النخيل)'), findsOneWidget);

        // Select synced project and confirm filtering
        await tester.tap(find.text('بالم فيو (مطور النخيل)').last);
        await tester.pumpAndSettle();

        expect(find.text('عميل المطور'), findsOneWidget);
        expect(find.text('عميل محلي'), findsNothing);
      },
    );

    testWidgets(
      'Distinguishes local and synced projects sharing identical names or missing developer names',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));

        const localSameName1 = Project(
          id: 'local_a',
          companyId: 'comp_1',
          name: 'النيل',
        );
        const localSameName2 = Project(
          id: 'local_b',
          companyId: 'comp_1',
          name: 'النيل',
        );
        final sharedSameNameNoDev = SharedUnitModel(
          id: 'shared_u_nodev',
          companyId: 'shared_comp_1',
          normalizedCompanyName: 'النخيل',
          developerName: '',
          sourceProjectId: 'dev_proj_nodev',
          sourceUnitId: 'dev_u_nodev',
          projectName: 'النيل',
          unitNumber: 'N-1',
          unitType: 'شقة',
          area: 100,
          price: 2000000,
          unitDetails: '',
          unitStatus: 'متاحة',
          createdAt: now,
          updatedAt: now,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(adminUser),
              ),
              adminCustomersProvider.overrideWith(
                (ref) => Stream.value(<Customer>[]),
              ),
              adminSalesListProvider.overrideWith(
                (ref) => Stream.value([salesUser]),
              ),
              rawNotificationsProvider.overrideWith(
                (ref) => Stream.value(<AppNotification>[]),
              ),
              projectsProvider.overrideWith(
                (ref) => Stream.value([localSameName1, localSameName2]),
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream.value([sharedSameNameNoDev]),
              ),
            ],
            child: const MaterialApp(home: AdminDashboard()),
          ),
        );
        await tester.pumpAndSettle();

        final projectDropdown = find.widgetWithText(
          DropdownButtonFormField<String>,
          'المشروع',
        );
        await tester.ensureVisible(projectDropdown);
        await tester.tap(projectDropdown);
        await tester.pumpAndSettle();

        expect(find.text('النيل (مطور)'), findsOneWidget);
        expect(find.text('النيل (محلي) • local_a'), findsOneWidget);
        expect(find.text('النيل (محلي) • local_b'), findsOneWidget);
      },
    );

    testWidgets(
      'Shows graceful helper states when projects are loading, empty, or errored',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));

        // 0. Both loading
        final pendingProjects = StreamController<List<Project>>();
        final pendingShared = StreamController<List<SharedUnitModel>>();
        addTearDown(() {
          pendingProjects.close();
          pendingShared.close();
        });
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('both_loading_case'),
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(adminUser),
              ),
              adminCustomersProvider.overrideWith(
                (ref) => Stream.value(<Customer>[]),
              ),
              adminSalesListProvider.overrideWith(
                (ref) => Stream.value([salesUser]),
              ),
              rawNotificationsProvider.overrideWith(
                (ref) => Stream.value(<AppNotification>[]),
              ),
              projectsProvider.overrideWith(
                (ref) => pendingProjects.stream,
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => pendingShared.stream,
              ),
            ],
            child: const MaterialApp(home: AdminDashboard()),
          ),
        );
        await tester.pump();
        expect(find.text('جاري تحميل المشاريع...'), findsOneWidget);

        // 1. Both empty
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('both_empty_case'),
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(adminUser),
              ),
              adminCustomersProvider.overrideWith(
                (ref) => Stream.value(<Customer>[]),
              ),
              adminSalesListProvider.overrideWith(
                (ref) => Stream.value([salesUser]),
              ),
              rawNotificationsProvider.overrideWith(
                (ref) => Stream.value(<AppNotification>[]),
              ),
              projectsProvider.overrideWith(
                (ref) => Stream.value(<Project>[]),
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream.value(<SharedUnitModel>[]),
              ),
            ],
            child: const MaterialApp(home: AdminDashboard()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('لا توجد مشاريع متاحة حالياً'), findsOneWidget);

        // 2. Shared units error while local project succeeds
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('shared_error_case'),
            overrides: [
              currentUserProfileProvider.overrideWith(
                (ref) => Stream.value(adminUser),
              ),
              adminCustomersProvider.overrideWith(
                (ref) => Stream.value(<Customer>[]),
              ),
              adminSalesListProvider.overrideWith(
                (ref) => Stream.value([salesUser]),
              ),
              rawNotificationsProvider.overrideWith(
                (ref) => Stream.value(<AppNotification>[]),
              ),
              projectsProvider.overrideWith(
                (ref) => Stream.value([localProject]),
              ),
              sharedUnitsStreamProvider.overrideWith(
                (ref) => Stream<List<SharedUnitModel>>.error('boom'),
              ),
            ],
            child: const MaterialApp(home: AdminDashboard()),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('تعذر تحميل مشاريع المطورين'), findsOneWidget);
      },
    );
  });

  group('Task 4: Forgot Password on LoginScreen', () {
    testWidgets(
      'Validates empty/invalid email, sends reset email, and shows clean Arabic success message',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));
        final fakeAuth = _FakeAuthRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(fakeAuth),
            ],
            child: const MaterialApp(home: LoginScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('نسيت كلمة المرور؟'));
        await tester.pumpAndSettle();

        // Empty submit
        await tester.tap(find.text('إرسال رابط التعيين'));
        await tester.pumpAndSettle();
        expect(find.text(AppConstants.msgRequiredField), findsOneWidget);
        expect(fakeAuth.resetEmails, isEmpty);

        // Invalid email
        final dialogField = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(dialogField, 'not-an-email');
        await tester.tap(find.text('إرسال رابط التعيين'));
        await tester.pumpAndSettle();
        expect(find.text('يرجى إدخال بريد إلكتروني صحيح'), findsOneWidget);
        expect(fakeAuth.resetEmails, isEmpty);

        // Valid email -> success
        await tester.enterText(dialogField, 'user@company.com');
        await tester.tap(find.text('إرسال رابط التعيين'));
        await tester.pumpAndSettle();
        expect(fakeAuth.resetEmails, ['user@company.com']);
        expect(
          find.textContaining('تم إرسال رابط إعادة تعيين كلمة المرور'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Maps FirebaseAuthException cleanly without exposing technical details',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));
        final fakeAuth = _FakeAuthRepository()
          ..nextResetError = FirebaseAuthException(
            code: 'too-many-requests',
            message: 'RAW_TECHNICAL_FIREBASE_MESSAGE',
          );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(fakeAuth),
            ],
            child: const MaterialApp(home: LoginScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('نسيت كلمة المرور؟'));
        await tester.pumpAndSettle();

        final dialogField = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(dialogField, 'user@company.com');
        await tester.tap(find.text('إرسال رابط التعيين'));
        await tester.pumpAndSettle();

        expect(
          find.text('تم إرسال عدة طلبات مؤخراً، يرجى المحاولة لاحقاً'),
          findsOneWidget,
        );
        expect(find.textContaining('RAW_TECHNICAL'), findsNothing);
      },
    );
  });

  group('Task 5: Demo Seed Debug Guard', () {
    testWidgets(
      'Five taps on logo open demo seed dialog in debug mode (test runner)',
      (tester) async {
        _setViewport(tester, const Size(1280, 900));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
            ],
            child: const MaterialApp(home: LoginScreen()),
          ),
        );
        await tester.pumpAndSettle();

        final logo = find.text('PropertyFlow CRM');
        for (var i = 0; i < 5; i++) {
          await tester.tap(logo);
          await tester.pump();
        }
        await tester.pumpAndSettle();

        expect(find.text('تهيئة بيانات العرض التجريبية'), findsOneWidget);
      },
    );
  });
}
