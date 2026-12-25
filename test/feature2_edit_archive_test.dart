import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/features/auth/data/auth_repository.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';
import 'package:propertflow/features/customers/domain/customer_activity_model.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';
import 'package:propertflow/features/customers/presentation/add_customer_dialog.dart';
import 'package:propertflow/features/customers/presentation/customer_details_screen.dart';
import 'package:propertflow/features/dashboard/presentation/admin_dashboard.dart';
import 'package:propertflow/features/dashboard/presentation/fresh_leads_screen.dart';
import 'package:propertflow/features/dashboard/presentation/sales_dashboard.dart';
import 'package:propertflow/features/notifications/data/notification_repository.dart';
import 'package:propertflow/features/notifications/domain/app_notification_model.dart';
import 'package:propertflow/features/properties/data/property_repository.dart';
import 'package:propertflow/features/properties/data/shared_property_repository.dart';
import 'package:propertflow/features/properties/domain/property_models.dart';
import 'package:propertflow/features/properties/domain/shared_unit_model.dart';
import 'package:propertflow/features/sales/presentation/admin_sales_screen.dart';

class _FakeCustomerRepository extends Fake implements CustomerRepository {
  Customer? lastFullOriginal;
  Customer? lastFullUpdated;
  String? lastActorId;
  String? lastActorName;
  Customer? lastArchivedCustomer;
  String? lastArchiveReason;
  Customer? lastRestoredCustomer;
  Object? nextFullError;

  @override
  Future<void> updateCustomerFull({
    required Customer original,
    required Customer updated,
    required String actorId,
    required String actorName,
  }) async {
    if (nextFullError != null) throw nextFullError!;
    lastFullOriginal = original;
    lastFullUpdated = updated;
    lastActorId = actorId;
    lastActorName = actorName;
  }

  @override
  Future<void> archiveCustomer({
    required Customer customer,
    required String actorId,
    required String actorName,
    String? reason,
  }) async {
    lastArchivedCustomer = customer;
    lastArchiveReason = reason;
    lastActorId = actorId;
    lastActorName = actorName;
  }

  @override
  Future<void> restoreCustomer({
    required Customer customer,
    required String actorId,
    required String actorName,
  }) async {
    lastRestoredCustomer = customer;
    lastActorId = actorId;
    lastActorName = actorName;
  }

  @override
  Future<String?> resolveSalesName(String salesId) async {
    if (salesId == 'sales_1') return 'أحمد علي';
    if (salesId == 'sales_2') return 'سارة حسن';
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
  final now = DateTime.now();
  final archivedAt = now.subtract(const Duration(days: 2));

  final adminUser = AppUser(
    uid: 'admin_1',
    name: 'المدير',
    email: 'admin@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleAdmin,
    isActive: true,
    createdAt: now,
  );

  final sales1 = AppUser(
    uid: 'sales_1',
    name: 'أحمد علي',
    email: 's1@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: now,
  );

  Customer makeCustomer({
    required String id,
    String name = 'عميل تجريبي',
    String phone = '01012345678',
    String phoneNormalized = '201012345678',
    String? email = 'client@test.com',
    String salesId = 'sales_1',
    String status = AppConstants.statusFresh,
    String? projectId = 'proj_legacy',
    String? projectName = 'مشروع محذوف',
    String? unitId = 'unit_legacy',
    String? unitName = 'مطور قديم - A101 (فيلا)',
    double price = 2500000,
    String? notes = 'ملاحظة قديمة',
    String? leadSource = AppConstants.leadSourceFacebook,
    DateTime? nextFollowUpAt,
    String? followUpType,
    bool isArchived = false,
    DateTime? archivedTime,
    String? archivedBy,
  }) {
    return Customer(
      id: id,
      companyId: 'comp_1',
      name: name,
      phone: phone,
      phoneNormalized: phoneNormalized,
      email: email,
      salesId: salesId,
      status: status,
      projectId: projectId,
      projectName: projectName,
      unitId: unitId,
      unitName: unitName,
      price: price,
      notes: notes,
      leadSource: leadSource,
      nextFollowUpAt: nextFollowUpAt,
      followUpType: followUpType,
      isArchived: isArchived,
      archivedAt: archivedTime,
      archivedBy: archivedBy,
      createdAt: now.subtract(const Duration(days: 5)),
      updatedAt: now.subtract(const Duration(days: 1)),
    );
  }

  group('Constants & Customer Model (Feature 2)', () {
    test('New activity types registered without modifying manualActivityTypes', () {
      expect(
        AppConstants.allActivityTypes,
        containsAll([
          AppConstants.activityCustomerEdited,
          AppConstants.activityArchived,
          AppConstants.activityRestored,
        ]),
      );
      expect(AppConstants.manualActivityTypes.length, 5);
      expect(
        AppConstants.activityTypeLabel(AppConstants.activityCustomerEdited),
        'تعديل بيانات العميل',
      );
      expect(
        AppConstants.activityTypeLabel(AppConstants.activityArchived),
        'أرشفة عميل',
      );
      expect(
        AppConstants.activityTypeLabel(AppConstants.activityRestored),
        'استرجاع عميل',
      );
      expect(
        AppConstants.activityTypeColor(AppConstants.activityCustomerEdited),
        Colors.indigo,
      );
      expect(
        AppConstants.activityTypeColor(AppConstants.activityArchived),
        Colors.brown,
      );
      expect(
        AppConstants.activityTypeColor(AppConstants.activityRestored),
        Colors.teal,
      );
      expect(
        AppConstants.activityTypeIcon(AppConstants.activityCustomerEdited),
        Icons.edit_note_outlined,
      );
      expect(
        AppConstants.activityTypeIcon(AppConstants.activityArchived),
        Icons.archive_outlined,
      );
      expect(
        AppConstants.activityTypeIcon(AppConstants.activityRestored),
        Icons.unarchive_outlined,
      );
    });

    test('Legacy Customer map defaults archive fields cleanly', () {
      final legacy = Customer.fromMap('legacy_1', {
        'companyId': 'comp_1',
        'name': 'عميل قديم',
        'phone': '01012345678',
        'phoneNormalized': '201012345678',
        'salesId': 'sales_1',
        'status': 'fresh',
        'price': 1000000,
        'createdAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
      });

      expect(legacy.isArchived, isFalse);
      expect(legacy.archivedAt, isNull);
      expect(legacy.archivedBy, isNull);
      expect(legacy.toMap()['isArchived'], isFalse);
      expect(legacy.toMap().containsKey('archivedAt'), isFalse);
      expect(legacy.toMap().containsKey('archivedBy'), isFalse);
    });

    test('Customer archive fields serialize & copyWith clear flags work', () {
      final archived = makeCustomer(
        id: 'c_arch',
        isArchived: true,
        archivedTime: archivedAt,
        archivedBy: 'admin_1',
      );
      final roundTrip = Customer.fromMap('c_arch', archived.toMap());
      expect(roundTrip.isArchived, isTrue);
      expect(roundTrip.archivedBy, 'admin_1');
      expect(roundTrip.archivedAt, isNotNull);

      final cleared = archived.copyWith(
        clearEmail: true,
        clearProject: true,
        clearUnit: true,
        clearArchive: true,
      );
      expect(cleared.email, isNull);
      expect(cleared.projectId, isNull);
      expect(cleared.projectName, isNull);
      expect(cleared.unitId, isNull);
      expect(cleared.unitName, isNull);
      expect(cleared.isArchived, isFalse);
      expect(cleared.archivedAt, isNull);
      expect(cleared.archivedBy, isNull);
    });

    test('buildSafeUpdateMap writes name, clears nullable fields, excludes archive/immutable', () {
      final original = makeCustomer(id: 'c_u');
      final updated = original.copyWith(
        name: 'اسم جديد',
        clearEmail: true,
        clearProject: true,
        clearUnit: true,
        isArchived: true,
        archivedAt: archivedAt,
        archivedBy: 'admin_1',
      );

      final map = CustomerRepository.buildSafeUpdateMap(
        updated: updated,
        baseline: original,
      );

      expect(map['name'], 'اسم جديد');
      expect(map['email'], isA<FieldValue>());
      expect(map['projectId'], isA<FieldValue>());
      expect(map['projectName'], isA<FieldValue>());
      expect(map['unitId'], isA<FieldValue>());
      expect(map['unitName'], isA<FieldValue>());
      expect(map.containsKey('isArchived'), isFalse);
      expect(map.containsKey('archivedAt'), isFalse);
      expect(map.containsKey('archivedBy'), isFalse);
      expect(map.containsKey('phone'), isFalse);
      expect(map.containsKey('phoneNormalized'), isFalse);
      expect(map.containsKey('companyId'), isFalse);
      expect(map.containsKey('salesId'), isFalse);
    });
  });

  group('AddCustomerDialog (Edit Mode)', () {
    testWidgets('Preserves deleted/legacy project & unit when editing name/phone', (tester) async {
      _setViewport(tester, const Size(1280, 900));
      final repo = _FakeCustomerRepository();
      final original = makeCustomer(
        id: 'c_legacy_unit',
        name: 'أحمد القديم',
        phone: '01012345678',
        projectId: 'deleted_proj_1',
        projectName: 'كمبوند قديم محذوف',
        unitId: 'deleted_unit_1',
        unitName: 'مطور قديم - V99 (فيلا)',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerRepositoryProvider.overrideWithValue(repo),
            projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
            sharedUnitsStreamProvider.overrideWith((ref) => Stream.value(const <SharedUnitModel>[])),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddCustomerDialog(initialCustomer: original),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تعديل بيانات العميل'), findsOneWidget);
      expect(find.text('حفظ التعديلات'), findsOneWidget);
      // Assignee dropdown and initial follow-up toggle are hidden in edit mode
      expect(find.text('تعيين لمسؤول المبيعات *'), findsNothing);
      expect(find.text('جدولة متابعة أولى (اختياري)'), findsNothing);
      // Preserved project and unit labels rendered
      expect(find.textContaining('كمبوند قديم محذوف'), findsOneWidget);
      expect(find.textContaining('مطور قديم - V99 (فيلا)'), findsOneWidget);

      // Update name only and submit
      final nameField = find.widgetWithText(TextFormField, 'اسم العميل *');
      await tester.enterText(nameField, 'أحمد المعدل');
      await tester.ensureVisible(find.text('حفظ التعديلات'));
      await tester.tap(find.text('حفظ التعديلات'));
      await tester.pumpAndSettle();

      expect(repo.lastFullUpdated, isNotNull);
      expect(repo.lastFullUpdated!.name, 'أحمد المعدل');
      expect(repo.lastFullUpdated!.projectId, 'deleted_proj_1');
      expect(repo.lastFullUpdated!.projectName, 'كمبوند قديم محذوف');
      expect(repo.lastFullUpdated!.unitId, 'deleted_unit_1');
      expect(repo.lastFullUpdated!.unitName, 'مطور قديم - V99 (فيلا)');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Shows duplicate phone error and disables submit for archived customer on 375x812', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final repo = _FakeCustomerRepository()
        ..nextFullError = const DuplicatePhoneException(AppConstants.msgDuplicateSales);
      final active = makeCustomer(id: 'c_dup', phone: '01012345678');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerRepositoryProvider.overrideWithValue(repo),
            projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
            sharedUnitsStreamProvider.overrideWith((ref) => Stream.value(const <SharedUnitModel>[])),
          ],
          child: MaterialApp(
            home: Scaffold(body: AddCustomerDialog(initialCustomer: active)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final phoneField = find.widgetWithText(TextFormField, 'رقم الهاتف (محمول مصري) *');
      await tester.enterText(phoneField, '01122334455');
      await tester.ensureVisible(find.text('حفظ التعديلات'));
      await tester.tap(find.text('حفظ التعديلات'));
      await tester.pumpAndSettle();

      expect(find.text(AppConstants.msgDuplicateSales), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Archived customer cannot be edited
      final archived = makeCustomer(
        id: 'c_arch_edit',
        isArchived: true,
        archivedTime: archivedAt,
        archivedBy: 'admin_1',
      );
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            customerRepositoryProvider.overrideWithValue(repo),
            projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
            sharedUnitsStreamProvider.overrideWith((ref) => Stream.value(const <SharedUnitModel>[])),
          ],
          child: MaterialApp(
            home: Scaffold(body: AddCustomerDialog(initialCustomer: archived)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppConstants.msgCannotEditArchived), findsOneWidget);
      final btn = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'حفظ التعديلات'),
      );
      expect(btn.onPressed, isNull);
      expect(tester.takeException(), isNull);
    });
  });

  group('CustomerDetailsScreen (Feature 2)', () {
    testWidgets('PopupMenu archives active customer with reason and no inline edit form on 375px', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final repo = _FakeCustomerRepository();
      final active = makeCustomer(id: 'c_det_act', salesId: 'sales_1');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerRepositoryProvider.overrideWithValue(repo),
            customerByIdProvider('c_det_act').overrideWith((ref) => Stream.value(active)),
            customerActivitiesProvider('c_det_act').overrideWith((ref) => Stream.value(const <CustomerActivity>[])),
          ],
          child: MaterialApp(home: CustomerDetailsScreen(customer: active)),
        ),
      );
      await tester.pumpAndSettle();

      // Single unified flow via PopupMenuButton; no inline edit fields
      expect(find.byTooltip('خيارات العميل'), findsOneWidget);
      expect(find.byKey(const ValueKey('edit_status_fresh')), findsNothing);

      await tester.tap(find.byTooltip('خيارات العميل'));
      await tester.pumpAndSettle();
      expect(find.text('تعديل بيانات العميل'), findsOneWidget);
      expect(find.text('أرشفة العميل'), findsOneWidget);
      expect(find.text('نقل العميل'), findsNothing); // Sales cannot reassign

      await tester.tap(find.text('أرشفة العميل'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'سبب الأرشفة (اختياري)'),
        'تأجيل الشراء',
      );
      await tester.tap(find.text('تأكيد الأرشفة'));
      await tester.pumpAndSettle();

      expect(repo.lastArchivedCustomer?.id, 'c_det_act');
      expect(repo.lastArchiveReason, 'تأجيل الشراء');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Archived banner shows quick restore action on 375x812 and 1280x900', (tester) async {
      final repo = _FakeCustomerRepository();
      final archived = makeCustomer(
        id: 'c_det_arch',
        salesId: 'sales_1',
        isArchived: true,
        archivedTime: archivedAt,
        archivedBy: 'admin_1',
      );

      for (final size in [const Size(375, 812), const Size(1280, 900)]) {
        _setViewport(tester, size);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
              customerRepositoryProvider.overrideWithValue(repo),
              customerByIdProvider('c_det_arch').overrideWith((ref) => Stream.value(archived)),
              customerActivitiesProvider('c_det_arch').overrideWith((ref) => Stream.value(const <CustomerActivity>[])),
            ],
            child: MaterialApp(home: CustomerDetailsScreen(customer: archived)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppConstants.msgArchivedBanner), findsOneWidget);
        expect(
          find.ancestor(
            of: find.text('استرجاع'),
            matching: find.bySubtype<ElevatedButton>(),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('خيارات العميل'));
        await tester.pumpAndSettle();
        expect(find.text('تعديل بيانات العميل'), findsNothing);
        expect(find.text('استرجاع العميل'), findsOneWidget);
        // Dismiss popup (in RTL the menu opens near top-left; tap barrier near bottom-center)
        await tester.tapAt(Offset(size.width / 2, size.height - 40));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      }

      // Restore via banner button
      await tester.tap(find.text('استرجاع'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('استرجاع').last);
      await tester.pumpAndSettle();
      expect(repo.lastRestoredCustomer?.id, 'c_det_arch');
    });
  });

  group('Dashboards & Secondary Views (Archive Isolation)', () {
    final activeFresh = makeCustomer(
      id: 'c_a1',
      name: 'نشط جديد',
      salesId: 'sales_1',
      status: AppConstants.statusFresh,
      nextFollowUpAt: now.subtract(const Duration(hours: 2)),
      followUpType: AppConstants.followUpCall,
    );
    final archivedLead = makeCustomer(
      id: 'c_a2',
      name: 'عميل مؤرشف مخفي',
      salesId: 'sales_1',
      status: AppConstants.statusFresh,
      nextFollowUpAt: now.subtract(const Duration(hours: 4)),
      followUpType: AppConstants.followUpWhatsapp,
      isArchived: true,
      archivedTime: archivedAt,
      archivedBy: 'admin_1',
    );

    testWidgets('AdminDashboard excludes archived from active stats/tabs and shows Archive tab', (tester) async {
      final repo = _FakeCustomerRepository();
      for (final size in [const Size(375, 812), const Size(1280, 900)]) {
        _setViewport(tester, size);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
              adminCustomersProvider.overrideWith((ref) => Stream.value([activeFresh, archivedLead])),
              adminSalesListProvider.overrideWith((ref) => Stream.value([sales1])),
              projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
              customerRepositoryProvider.overrideWithValue(repo),
              rawNotificationsProvider.overrideWith((ref) => Stream.value(const <AppNotification>[])),
            ],
            child: const MaterialApp(home: AdminDashboard()),
          ),
        );
        await tester.pumpAndSettle();

        // Active tab shows 1 customer, NOT archivedLead
        expect(find.text('كل عملاء الشركة (1)'), findsOneWidget);
        expect(find.text('نشط جديد'), findsOneWidget);
        expect(find.text('عميل مؤرشف مخفي'), findsNothing);
        expect(find.text('الأرشيف (1)'), findsOneWidget);

        // Open Archive tab
        await tester.ensureVisible(find.text('الأرشيف (1)'));
        await tester.tap(find.text('الأرشيف (1)'));
        await tester.pumpAndSettle();

        expect(find.text('عميل مؤرشف مخفي'), findsOneWidget);
        expect(find.text('مؤرشف'), findsOneWidget);
        expect(find.text('استرجاع'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('SalesDashboard toggles active/archived and excludes archived from KPIs', (tester) async {
      final repo = _FakeCustomerRepository();
      for (final size in [const Size(375, 812), const Size(1280, 900)]) {
        _setViewport(tester, size);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
              salesCustomersProvider.overrideWith((ref) => Stream.value([activeFresh, archivedLead])),
              customerRepositoryProvider.overrideWithValue(repo),
              rawNotificationsProvider.overrideWith((ref) => Stream.value(const <AppNotification>[])),
            ],
            child: const MaterialApp(home: SalesDashboard()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('العملاء النشطون'), findsOneWidget);
        expect(find.text('الأرشيف (1)'), findsOneWidget);
        expect(find.text('عملائي (1)'), findsOneWidget);
        expect(find.text('نشط جديد'), findsOneWidget);
        expect(find.text('عميل مؤرشف مخفي'), findsNothing);

        await tester.ensureVisible(find.text('الأرشيف (1)'));
        await tester.tap(find.text('الأرشيف (1)'));
        await tester.pumpAndSettle();

        expect(find.text('عميل مؤرشف مخفي'), findsOneWidget);
        expect(find.text('استرجاع'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('FreshLeadsScreen excludes archived fresh leads', (tester) async {
      _setViewport(tester, const Size(1280, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminCustomersProvider.overrideWith((ref) => Stream.value([activeFresh, archivedLead])),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1])),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: FreshLeadsScreen())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('نشط جديد'), findsOneWidget);
      expect(find.text('عميل مؤرشف مخفي'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AdminSalesScreen excludes archived from active counts & shows subtle archived note', (tester) async {
      _setViewport(tester, const Size(1280, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminCustomersProvider.overrideWith((ref) => Stream.value([activeFresh, archivedLead])),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1])),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: AdminSalesScreen())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('العملاء المسندون: 1'), findsOneWidget);
      expect(find.text('متابعات مجدولة: 1'), findsOneWidget);
      expect(find.text('(+ 1 مؤرشف)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
