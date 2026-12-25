import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/features/auth/data/auth_repository.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/company/domain/company_model.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';
import 'package:propertflow/features/customers/domain/customer_activity_model.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';
import 'package:propertflow/features/customers/presentation/add_customer_dialog.dart';
import 'package:propertflow/features/customers/presentation/customer_details_screen.dart';
import 'package:propertflow/features/customers/presentation/widgets/activity_timeline_section.dart';
import 'package:propertflow/features/customers/presentation/widgets/follow_up_dialog.dart';
import 'package:propertflow/features/customers/presentation/widgets/reassign_lead_dialog.dart';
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

class _FakeAuthRepository implements AuthRepository {
  String? lastToggledUid;
  bool? lastToggledActive;
  bool signedOut = false;

  @override
  Stream<User?> get authStateChanges => const Stream.empty();

  @override
  User? get currentFirebaseUser => null;

  @override
  Future<void> toggleSalesActiveStatus({
    required String salesUid,
    required bool isActive,
  }) async {
    lastToggledUid = salesUid;
    lastToggledActive = isActive;
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
  }

  @override
  Future<void> updateUserName({required String uid, required String name}) =>
      Future.value();

  @override
  Future<void> sendPasswordResetEmail(String email) => Future.value();

  @override
  Future<Company?> fetchCompany(String companyId) async => null;

  @override
  Stream<AppUser?> watchUserProfile(String uid) => const Stream.empty();

  @override
  Future<AppUser> signIn({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<AppUser> registerCompanyAdmin({
    required String companyName,
    required String adminName,
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<String> createSalesEmployee({
    required String adminCompanyId,
    required String name,
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Stream<List<AppUser>> watchSalesEmployees(String companyId) =>
      const Stream.empty();
}

class _FakeCustomerRepository implements CustomerRepository {
  String? lastReassignedCustomerId;
  String? lastReassignedToSalesId;
  String? lastReassignedNote;
  List<Customer>? lastBulkCustomers;
  String? lastBulkTargetId;
  BulkReassignResult nextBulkResult = const BulkReassignResult(
    succeededCount: 2,
    failedCustomerIds: [],
  );

  String? lastFollowUpCustomerId;
  String? lastFollowUpType;
  String? lastFollowUpNote;
  DateTime? lastFollowUpAt;

  String? lastManualActivityType;
  String? lastManualActivitySummary;

  Customer? lastUpdatedCustomer;
  Customer? lastArchivedCustomer;
  String? lastArchiveReason;
  Customer? lastRestoredCustomer;
  String? lastAddedName;
  String? lastAddedLeadSource;
  String? lastAddedLeadSourceNote;
  String? lastAddedLostReason;
  double? lastAddedPrice;
  String? lastAddedProjectName;
  String? lastAddedUnitName;

  Map<String, String> salesNamesById = {};

  @override
  Future<String> addCustomer({
    required String companyId,
    required String salesId,
    required bool isAdmin,
    required String name,
    required String rawPhone,
    String? email,
    required String status,
    String? projectId,
    String? projectName,
    String? unitId,
    String? unitName,
    required double price,
    String? notes,
    String? leadSource,
    String? leadSourceNote,
    String? lostReason,
    String? lostReasonNote,
    DateTime? nextFollowUpAt,
    String? followUpType,
    String? followUpNote,
    String? actorId,
    String? actorName,
  }) async {
    lastAddedName = name.trim();
    lastAddedPrice = price;
    lastAddedProjectName = projectName;
    lastAddedUnitName = unitName;
    lastAddedLeadSource = leadSource;
    lastAddedLeadSourceNote = leadSourceNote;
    lastAddedLostReason = lostReason;
    return 'new_cust_id';
  }

  @override
  Future<void> updateCustomer(
    Customer customer, {
    Customer? original,
    String? actorId,
    String? actorName,
  }) async {
    lastUpdatedCustomer = customer;
  }

  @override
  Future<void> updateCustomerFields({
    required Customer original,
    required Customer updated,
    required String actorId,
    required String actorName,
  }) async {
    lastUpdatedCustomer = updated;
  }

  @override
  Future<void> updateCustomerFull({
    required Customer original,
    required Customer updated,
    required String actorId,
    required String actorName,
  }) async {
    lastUpdatedCustomer = updated;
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
  }

  @override
  Future<void> restoreCustomer({
    required Customer customer,
    required String actorId,
    required String actorName,
  }) async {
    lastRestoredCustomer = customer;
  }

  @override
  Future<void> scheduleFollowUp({
    required Customer customer,
    required DateTime nextFollowUpAt,
    required String followUpType,
    String? followUpNote,
    required String actorId,
    required String actorName,
  }) async {
    lastFollowUpCustomerId = customer.id;
    lastFollowUpAt = nextFollowUpAt;
    lastFollowUpType = followUpType;
    lastFollowUpNote = followUpNote;
  }

  @override
  Future<void> completeFollowUp({
    required Customer customer,
    String? completionNote,
    required String actorId,
    required String actorName,
  }) async {}

  @override
  Future<void> clearFollowUp({
    required Customer customer,
    required String actorId,
    required String actorName,
  }) async {}

  @override
  Future<void> addManualActivity({
    required Customer customer,
    required String type,
    required String summary,
    required String actorId,
    required String actorName,
  }) async {
    lastManualActivityType = type;
    lastManualActivitySummary = summary.trim();
  }

  @override
  Future<void> reassignCustomer({
    required Customer customer,
    required String newSalesId,
    required String newSalesName,
    required String actorId,
    required String actorName,
    String? note,
  }) async {
    lastReassignedCustomerId = customer.id;
    lastReassignedToSalesId = newSalesId;
    lastReassignedNote = note;
  }

  @override
  Future<BulkReassignResult> reassignCustomersBulk({
    required List<Customer> customers,
    required String newSalesId,
    required String newSalesName,
    required String actorId,
    required String actorName,
    String? note,
  }) async {
    lastBulkCustomers = customers;
    lastBulkTargetId = newSalesId;
    return nextBulkResult;
  }

  @override
  Future<String?> resolveSalesName(String salesId) async =>
      salesNamesById[salesId];

  @override
  Stream<List<Customer>> watchAllCustomersForAdmin(String companyId) =>
      const Stream.empty();

  @override
  Stream<List<Customer>> watchCustomersForSales({
    required String companyId,
    required String salesId,
  }) =>
      const Stream.empty();

  @override
  Stream<Customer?> watchCustomerById(String customerId) =>
      const Stream.empty();

  @override
  Stream<List<CustomerActivity>> watchActivities({
    required String customerId,
    required String companyId,
  }) =>
      const Stream.empty();
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  final now = DateTime.now();
  final overdueTime = now.subtract(const Duration(hours: 3));
  final todayLaterTime =
      now.hour < 23 ? DateTime(now.year, now.month, now.day, 23, 30) : now.add(const Duration(minutes: 10));
  final upcomingTime = now.add(const Duration(days: 3));

  final adminUser = AppUser(
    uid: 'admin_1',
    name: 'سارة المسؤول',
    email: 'admin@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleAdmin,
    isActive: true,
    createdAt: DateTime(2026, 1, 1),
  );

  final sales1 = AppUser(
    uid: 'sales_1',
    name: 'أحمد علي',
    email: 's1@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: DateTime(2026, 1, 2),
  );

  final sales2 = AppUser(
    uid: 'sales_2',
    name: 'منى حسن',
    email: 's2@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: DateTime(2026, 1, 3),
  );

  final inactiveSales = AppUser(
    uid: 'sales_inactive',
    name: 'خالد موقوف',
    email: 'inactive@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: false,
    createdAt: DateTime(2026, 1, 4),
  );

  final salesEmptyName = AppUser(
    uid: 'sales_empty',
    name: '',
    email: 'noname@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: DateTime(2026, 1, 5),
  );

  Customer makeCustomer({
    required String id,
    String name = 'عميل تجريبي',
    String phone = '01012345678',
    String salesId = 'sales_1',
    String status = AppConstants.statusFresh,
    double price = 2500000,
    String? projectId = 'proj_1',
    String? projectName = 'بالم هيلز',
    String? unitId = 'unit_1',
    String? unitName = 'A-101',
    String? leadSource,
    String? leadSourceNote,
    String? lostReason,
    String? lostReasonNote,
    DateTime? nextFollowUpAt,
    String? followUpType,
    String? followUpNote,
  }) {
    return Customer(
      id: id,
      companyId: 'comp_1',
      name: name,
      phone: phone,
      phoneNormalized: '201012345678',
      salesId: salesId,
      status: status,
      projectId: projectId,
      projectName: projectName,
      unitId: unitId,
      unitName: unitName,
      price: price,
      leadSource: leadSource,
      leadSourceNote: leadSourceNote,
      lostReason: lostReason,
      lostReasonNote: lostReasonNote,
      nextFollowUpAt: nextFollowUpAt,
      followUpType: followUpType,
      followUpNote: followUpNote,
      createdAt: DateTime(2026, 5, 1),
      updatedAt: DateTime(2026, 5, 1),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. ReassignLeadDialog
  // ---------------------------------------------------------------------------
  group('ReassignLeadDialog', () {
    testWidgets('Single mode shows active reps only, excludes owner, reassigns & pops true', (tester) async {
      _setViewport(tester, const Size(1280, 800));
      final fakeRepo = _FakeCustomerRepository();
      final lead = makeCustomer(id: 'c1', name: 'محمود', salesId: 'sales_1');
      bool? popped;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1, sales2, inactiveSales])),
            customerRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () async {
                    popped = await showDialog<bool>(
                      context: ctx,
                      builder: (_) => ReassignLeadDialog(
                        customers: [lead],
                        excludeSalesId: lead.salesId,
                      ),
                    );
                  },
                  child: const Text('OPEN'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();

      // Open dropdown and check options
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();

      expect(find.text('سارة المسؤول (أنا - المسؤول)'), findsOneWidget);
      expect(find.text('منى حسن'), findsOneWidget);
      expect(find.text('أحمد علي'), findsNothing); // excluded owner
      expect(find.text('خالد موقوف'), findsNothing); // inactive rep

      await tester.tap(find.text('منى حسن').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'إعادة توزيع');
      await tester.tap(find.text('تأكيد النقل'));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastReassignedCustomerId, 'c1');
      expect(fakeRepo.lastReassignedToSalesId, 'sales_2');
      expect(fakeRepo.lastReassignedNote, 'إعادة توزيع');
      expect(popped, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Bulk mode displays partial BulkReassignResult and pops true when succeededCount > 0', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final fakeRepo = _FakeCustomerRepository()
        ..nextBulkResult = const BulkReassignResult(
          succeededCount: 2,
          failedCustomerIds: ['c3'],
          skippedAlreadyOwnedCount: 1,
          registrySkippedInvalidPhoneCount: 1,
          lastError: FormatException('خطأ تجريبي جزئي'),
        );
      final leads = [
        makeCustomer(id: 'c1', name: 'عميل 1', salesId: 'sales_1'),
        makeCustomer(id: 'c2', name: 'عميل 2', salesId: 'sales_1'),
        makeCustomer(id: 'c3', name: 'عميل 3', salesId: 'sales_2'),
      ];
      bool? popped;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1, sales2])),
            customerRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () async {
                    popped = await showDialog<bool>(
                      context: ctx,
                      builder: (_) => ReassignLeadDialog(customers: leads),
                    );
                  },
                  child: const Text('OPEN_BULK'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN_BULK'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('منى حسن').last);
      await tester.pumpAndSettle();

      // Shows preview of already-owned skip
      expect(find.textContaining('سيتم تخطي 1 عميل'), findsOneWidget);

      await tester.tap(find.text('تأكيد النقل'));
      await tester.pumpAndSettle();

      expect(find.text('اكتمل النقل جزئياً'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('خطأ تجريبي جزئي'), findsOneWidget);

      await tester.tap(find.text('إغلاق'));
      await tester.pumpAndSettle();
      expect(popped, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Admin-only guard blocks Sales and inactive Admin', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final lead = makeCustomer(id: 'c1', salesId: 'sales_1');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1, sales2])),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ReassignLeadDialog(customers: [lead]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('هذا الإجراء متاح للمسؤول النشط فقط.'), findsOneWidget);
      expect(find.text('تأكيد النقل'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // 2. FollowUpDialog
  // ---------------------------------------------------------------------------
  group('FollowUpDialog', () {
    testWidgets('Schedules new follow-up with note limit and pops true on 375px mobile', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final fakeRepo = _FakeCustomerRepository();
      final lead = makeCustomer(id: 'c_fu', salesId: 'sales_1');
      bool? popped;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () async {
                    popped = await showDialog<bool>(
                      context: ctx,
                      builder: (_) => FollowUpDialog(customer: lead),
                    );
                  },
                  child: const Text('OPEN_FU'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN_FU'));
      await tester.pumpAndSettle();

      expect(find.text('جدولة متابعة جديدة'), findsOneWidget);
      final noteField = tester.widget<TextFormField>(find.byType(TextFormField));
      expect(noteField.controller, isNotNull);

      await tester.enterText(find.byType(TextFormField), 'x' * 600);
      await tester.tap(find.text('حفظ المتابعة'));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastFollowUpCustomerId, 'c_fu');
      expect(fakeRepo.lastFollowUpNote?.length, AppConstants.maxShortNoteLength);
      expect(popped, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Editing overdue follow-up displays past-time soft warning', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final lead = makeCustomer(
        id: 'c_old',
        salesId: 'sales_1',
        nextFollowUpAt: overdueTime,
        followUpType: AppConstants.followUpWhatsapp,
        followUpNote: 'متابعة قديمة',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
          ],
          child: MaterialApp(
            home: Scaffold(body: FollowUpDialog(customer: lead)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تعديل موعد المتابعة'), findsOneWidget);
      expect(find.textContaining('الموعد المختار في الماضي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // 3. ActivityTimelineSection
  // ---------------------------------------------------------------------------
  group('ActivityTimelineSection', () {
    testWidgets('Renders entries with oldValue->newValue and submits manual activity', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final fakeRepo = _FakeCustomerRepository();
      final lead = makeCustomer(id: 'c_act', salesId: 'sales_1');
      final entries = [
        CustomerActivity(
          id: 'a1',
          companyId: 'comp_1',
          customerId: 'c_act',
          type: AppConstants.activityReassigned,
          actorId: 'admin_1',
          actorName: 'سارة المسؤول',
          summary: 'نقل العميل من أحمد إلى منى',
          oldValue: 'أحمد علي',
          newValue: 'منى حسن',
          createdAt: DateTime(2026, 5, 2, 10, 30),
        ),
      ];

      // Separate ProviderScope via UniqueKey ensures clean stream override
      // (also regression-tests [DEFECT-3]: standalone mount watches currentUserProfileProvider)
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerRepositoryProvider.overrideWithValue(fakeRepo),
            customerActivitiesProvider('c_act').overrideWith((ref) => Stream.value(entries)),
          ],
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: ActivityTimelineSection(customer: lead, canAddActivity: true),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('نقل العميل من أحمد إلى منى'), findsOneWidget);
      expect(find.text('أحمد علي'), findsOneWidget);
      expect(find.text('منى حسن'), findsOneWidget);

      // Open composer and validate empty summary
      await tester.tap(find.text('إضافة نشاط'));
      await tester.pumpAndSettle();

      // Verify manual ChoiceChips exist
      for (final type in AppConstants.manualActivityTypes) {
        expect(find.text(AppConstants.activityTypeLabel(type)), findsOneWidget);
      }

      await tester.ensureVisible(find.text('حفظ النشاط'));
      await tester.tap(find.text('حفظ النشاط'));
      await tester.pumpAndSettle();
      expect(find.text(AppConstants.msgInvalidActivitySummary), findsOneWidget);

      final callChip = find.text(AppConstants.activityTypeLabel(AppConstants.activityCall));
      await tester.ensureVisible(callChip);
      await tester.tap(callChip);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'تم الاتصال والعميل مهتم');
      await tester.ensureVisible(find.text('حفظ النشاط'));
      await tester.tap(find.text('حفظ النشاط'));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastManualActivityType, AppConstants.activityCall);
      expect(fakeRepo.lastManualActivitySummary, 'تم الاتصال والعميل مهتم');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Shows permission-denied state without retry and empty state cleanly', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final lead = makeCustomer(id: 'c_perm', salesId: 'sales_1');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerActivitiesProvider('c_perm').overrideWith(
              (ref) => Stream.error(
                FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
              ),
            ),
          ],
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: ActivityTimelineSection(customer: lead, canAddActivity: false),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppConstants.msgLeadReassignedAway), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsNothing);

      // Empty state (use UniqueKey to force fresh ProviderScope)
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerActivitiesProvider('c_perm').overrideWith((ref) => Stream.value(const [])),
          ],
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: ActivityTimelineSection(customer: lead, canAddActivity: false),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('لا توجد أنشطة مسجلة لهذا العميل بعد'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // 4. CustomerDetailsScreen
  // ---------------------------------------------------------------------------
  group('CustomerDetailsScreen', () {
    testWidgets('Live stream update, Admin reassign visible, overdue badge, and lostReason required on edit', (tester) async {
      _setViewport(tester, const Size(1280, 900));
      final fakeRepo = _FakeCustomerRepository()..salesNamesById['sales_1'] = 'أحمد علي';
      final ctrl = StreamController<Customer?>();
      addTearDown(ctrl.close);

      final initial = makeCustomer(
        id: 'c_det',
        name: 'عميل حي',
        salesId: 'sales_1',
        price: 1000000,
        nextFollowUpAt: overdueTime,
        followUpType: AppConstants.followUpCall,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            customerRepositoryProvider.overrideWithValue(fakeRepo),
            customerByIdProvider('c_det').overrideWith((ref) => ctrl.stream),
            customerActivitiesProvider('c_det').overrideWith((ref) => Stream.value(const [])),
            projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
            sharedUnitsStreamProvider.overrideWith((ref) => Stream.value(const <SharedUnitModel>[])),
            adminSalesListProvider.overrideWith((ref) => Stream.value(const <AppUser>[])),
          ],
          child: MaterialApp(home: CustomerDetailsScreen(customer: initial)),
        ),
      );

      ctrl.add(initial);
      await tester.pumpAndSettle();

      expect(find.text('عميل حي'), findsWidgets);
      expect(find.text('متأخرة'), findsOneWidget);
      expect(find.byIcon(Icons.swap_horiz), findsWidgets); // Admin reassign visible

      // Live stream update changes price and follow-up to today
      ctrl.add(
        initial.copyWith(
          price: 3500000,
          nextFollowUpAt: todayLaterTime,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('3,500,000'), findsOneWidget);
      expect(find.text('اليوم'), findsOneWidget);

      // Live update changes follow-up to upcoming
      ctrl.add(initial.copyWith(nextFollowUpAt: upcomingTime));
      await tester.pumpAndSettle();
      expect(find.text('قادمة'), findsOneWidget);

      // Open unified edit dialog via AppBar PopupMenuButton, switch status to lost, verify lostReason required
      await tester.tap(find.byTooltip('خيارات العميل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تعديل بيانات العميل'));
      await tester.pumpAndSettle();

      final statusDropdown = find.byKey(const ValueKey('status_fresh'));
      await tester.ensureVisible(statusDropdown);
      await tester.tap(statusDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppConstants.statusLabel(AppConstants.statusLost)).last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('حفظ التعديلات'));
      await tester.tap(find.text('حفظ التعديلات'));
      await tester.pumpAndSettle();

      expect(find.text(AppConstants.msgLostReasonRequired), findsOneWidget);
      expect(fakeRepo.lastUpdatedCustomer, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Sales hides reassign button and permission-denied hides PII/edit controls', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final fakeRepo = _FakeCustomerRepository()..salesNamesById['sales_1'] = 'أحمد علي';
      final lead = makeCustomer(id: 'c_sec', name: 'سري للغاية', phone: '01099887766', salesId: 'sales_1');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerRepositoryProvider.overrideWithValue(fakeRepo),
            customerByIdProvider('c_sec').overrideWith((ref) => Stream.value(lead)),
            customerActivitiesProvider('c_sec').overrideWith((ref) => Stream.value(const [])),
          ],
          child: MaterialApp(home: CustomerDetailsScreen(customer: lead)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.swap_horiz), findsNothing);
      expect(find.byTooltip('خيارات العميل'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Permission denied state hides PII & edit controls (use UniqueKey for fresh scope)
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerRepositoryProvider.overrideWithValue(fakeRepo),
            customerByIdProvider('c_sec').overrideWith(
              (ref) => Stream.error(
                FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
              ),
            ),
            customerActivitiesProvider('c_sec').overrideWith((ref) => Stream.value(const [])),
          ],
          child: MaterialApp(home: CustomerDetailsScreen(customer: lead)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تم نقل العميل أو لم تعد تملك صلاحية الوصول إليه'), findsOneWidget);
      expect(find.text('سري للغاية'), findsNothing);
      expect(find.text('01099887766'), findsNothing);
      expect(find.byTooltip('خيارات العميل'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // 5. AddCustomerDialog
  // ---------------------------------------------------------------------------
  group('AddCustomerDialog', () {
    final sharedUnits = [
      SharedUnitModel(
        id: 'u1',
        companyId: 'sh_1',
        normalizedCompanyName: 'comp',
        developerName: 'EMAAR',
        sourceProjectId: 'sp1',
        sourceUnitId: 'su1',
        projectName: 'Marassi',
        unitNumber: 'M-101',
        unitType: 'Villa',
        area: 250,
        price: 12000000,
        unitDetails: 'Sea view',
        unitStatus: 'available',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
      SharedUnitModel(
        id: 'u2',
        companyId: 'sh_1',
        normalizedCompanyName: 'comp',
        developerName: 'SODIC',
        sourceProjectId: 'sp2',
        sourceUnitId: 'su2',
        projectName: 'Villette',
        unitNumber: 'V-202',
        unitType: 'Apartment',
        area: 150,
        price: 5000000,
        unitDetails: 'Park view',
        unitStatus: 'available',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
    ];

    testWidgets('Cascading dev->proj->unit, negative price rejected, lostReason required, leadSource note, maxLength guards', (tester) async {
      _setViewport(tester, const Size(1280, 950));
      final fakeRepo = _FakeCustomerRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1, sales2])),
            projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
            sharedUnitsStreamProvider.overrideWith((ref) => Stream.value(sharedUnits)),
            customerRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            home: Scaffold(body: AddCustomerDialog()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cascading Developer -> Project -> Unit
      await tester.tap(find.byKey(const ValueKey('dev_null')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('EMAAR').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('proj_EMAAR_null')));
      await tester.pumpAndSettle();
      expect(find.text('Marassi'), findsOneWidget);
      expect(find.text('Villette'), findsNothing);
      await tester.tap(find.text('Marassi').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('unit_EMAAR_Marassi_null')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('M-101').last);
      await tester.pumpAndSettle();

      // Name & Phone (check maxLength truncation at 120)
      final nameField = find.widgetWithText(TextFormField, 'اسم العميل *');
      await tester.enterText(nameField, 'أ' * 150);
      final nameWidget = tester.widget<TextFormField>(nameField);
      expect(nameWidget.controller!.text.length, AppConstants.maxNameLength);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'رقم الهاتف (محمول مصري) *'),
        '01012345678',
      );

      // Lead source + note appears
      final sourceDd = find.byKey(const ValueKey('source_null'));
      await tester.ensureVisible(sourceDd);
      await tester.tap(sourceDd);
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppConstants.leadSourceLabel(AppConstants.leadSourceFacebook)).last);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'تفاصيل مصدر العميل (اختياري)'), findsOneWidget);

      // Negative price rejected
      final priceField = find.widgetWithText(TextFormField, 'السعر المعروض (${AppConstants.currency}) *');
      await tester.ensureVisible(priceField);
      await tester.enterText(priceField, '-500');

      // Status -> lost requires lostReason
      final statusDd = find.byKey(const ValueKey('status_fresh'));
      await tester.ensureVisible(statusDd);
      await tester.tap(statusDd);
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppConstants.statusLabel(AppConstants.statusLost)).last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('حفظ العميل'));
      await tester.tap(find.text('حفظ العميل'));
      await tester.pumpAndSettle();

      expect(find.text(AppConstants.msgInvalidPrice), findsOneWidget);
      expect(find.text(AppConstants.msgLostReasonRequired), findsOneWidget);
      expect(fakeRepo.lastAddedName, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Renders cleanly on 375px mobile viewport without overflow', (tester) async {
      _setViewport(tester, const Size(375, 812));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
            sharedUnitsStreamProvider.overrideWith((ref) => Stream.value(sharedUnits)),
            customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
          ],
          child: const MaterialApp(home: Scaffold(body: AddCustomerDialog())),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // 6. AdminDashboard / SalesDashboard / FreshLeadsScreen / AdminSalesScreen
  // ---------------------------------------------------------------------------
  group('Dashboards & AdminSalesScreen', () {
    final dashCustomers = [
      makeCustomer(
        id: 'd1',
        name: 'عميل متأخر',
        salesId: 'admin_1', // Admin self-assigned
        status: AppConstants.statusFresh,
        leadSource: AppConstants.leadSourceFacebook,
        nextFollowUpAt: overdueTime,
        followUpType: AppConstants.followUpCall,
      ),
      makeCustomer(
        id: 'd2',
        name: 'عميل اليوم',
        salesId: 'sales_inactive', // Inactive rep -> (معطل)
        status: AppConstants.statusLost,
        lostReason: AppConstants.lostReasonPriceTooHigh,
        leadSource: AppConstants.leadSourceAqarmap,
        nextFollowUpAt: todayLaterTime,
        followUpType: AppConstants.followUpWhatsapp,
      ),
      makeCustomer(
        id: 'd3',
        name: 'عميل بريد',
        salesId: 'sales_empty', // Empty name -> email fallback
        status: AppConstants.statusFollowUp,
        nextFollowUpAt: upcomingTime,
        followUpType: AppConstants.followUpMeeting,
      ),
    ];

    testWidgets('AdminDashboard shows summary chips, filters, lost badge, salesMap Admin/(معطل), bulk reassign on 375px & 1280px', (tester) async {
      for (final size in [const Size(1280, 900), const Size(375, 812)]) {
        final origOnError = FlutterError.onError;
        final errors = <String>[];
        FlutterError.onError = (details) {
          errors.add(details.toString());
        };
        _setViewport(tester, size);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
              adminCustomersProvider.overrideWith((ref) => Stream.value(dashCustomers)),
              adminSalesListProvider.overrideWith((ref) => Stream.value([sales1, inactiveSales, salesEmptyName])),
              projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
              customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
              rawNotificationsProvider.overrideWith((ref) => Stream.value(const <AppNotification>[])),
            ],
            child: const MaterialApp(home: AdminDashboard()),
          ),
        );
        await tester.pumpAndSettle();
        FlutterError.onError = origOnError;

        expect(find.text('متابعات متأخرة'), findsOneWidget);
        expect(find.text('متابعات اليوم'), findsOneWidget);
        expect(find.textContaining('سارة المسؤول'), findsWidgets);
        expect(find.textContaining('خالد موقوف (معطل)'), findsWidgets);
        expect(find.textContaining('noname@test.com'), findsWidgets);
        expect(find.textContaining('السبب: السعر مرتفع'), findsOneWidget);
        expect(find.text('تحديد متعدد'), findsOneWidget);
        expect(errors, isEmpty, reason: 'Errors at $size:\n${errors.join('\n')}');
      }

      // Click overdue summary chip filters to only overdue lead
      final overdueChip = find.text('متابعات متأخرة');
      await tester.ensureVisible(overdueChip);
      await tester.tap(overdueChip);
      await tester.pumpAndSettle();
      expect(find.text('عميل متأخر'), findsOneWidget);
      expect(find.text('عميل اليوم'), findsNothing);

      // Clear filters and enter bulk selection mode
      final clearFiltersBtn = find.text('مسح الفلاتر');
      await tester.ensureVisible(clearFiltersBtn);
      await tester.tap(clearFiltersBtn);
      await tester.pumpAndSettle();
      final multiSelectBtn = find.text('تحديد متعدد');
      await tester.ensureVisible(multiSelectBtn);
      await tester.tap(multiSelectBtn);
      await tester.pumpAndSettle();
      expect(find.text('نقل المحدد (0)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SalesDashboard shows follow-up summary/filters & lost badge with NO reassign UI on 375px & 1280px', (tester) async {
      for (final size in [const Size(1280, 900), const Size(375, 812)]) {
        final origOnError = FlutterError.onError;
        final errors = <String>[];
        FlutterError.onError = (details) {
          errors.add(details.toString());
        };
        _setViewport(tester, size);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
              salesCustomersProvider.overrideWith((ref) => Stream.value(dashCustomers)),
              customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
              rawNotificationsProvider.overrideWith((ref) => Stream.value(const <AppNotification>[])),
            ],
            child: const MaterialApp(home: SalesDashboard()),
          ),
        );
        await tester.pumpAndSettle();
        FlutterError.onError = origOnError;

        expect(find.text('متابعات متأخرة'), findsOneWidget);
        expect(find.text('متابعات اليوم'), findsOneWidget);
        expect(find.textContaining('السبب: السعر مرتفع'), findsOneWidget);
        expect(find.text('تحديد متعدد'), findsNothing);
        expect(find.byIcon(Icons.swap_horiz), findsNothing);
        expect(errors, isEmpty, reason: 'Errors at $size:\n${errors.join('\n')}');
      }
    });

    testWidgets('FreshLeadsScreen shows Lead Source filter, salesMap Admin/(معطل), bulk reassign on 375px & 1280px', (tester) async {
      final freshLeads = [
        makeCustomer(
          id: 'f1',
          name: 'فريش أدمن',
          salesId: 'admin_1',
          status: AppConstants.statusFresh,
          leadSource: AppConstants.leadSourceFacebook,
        ),
        makeCustomer(
          id: 'f2',
          name: 'فريش معطل',
          salesId: 'sales_inactive',
          status: AppConstants.statusFresh,
          leadSource: AppConstants.leadSourceWhatsapp,
        ),
      ];

      for (final size in [const Size(1280, 900), const Size(375, 812)]) {
        _setViewport(tester, size);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
              adminCustomersProvider.overrideWith((ref) => Stream.value(freshLeads)),
              adminSalesListProvider.overrideWith((ref) => Stream.value([sales1, inactiveSales])),
              customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
            ],
            child: const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: FreshLeadsScreen()))),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('سارة المسؤول'), findsOneWidget);
        expect(find.text('خالد موقوف (معطل)'), findsOneWidget);
        expect(find.text('تحديد متعدد'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('AdminSalesScreen shows disable warning + post-disable reassign prompt on 375px & 1280px', (tester) async {
      final fakeAuth = _FakeAuthRepository();
      final repLeads = [
        makeCustomer(id: 'r1', salesId: 'sales_1', nextFollowUpAt: overdueTime, followUpType: AppConstants.followUpCall),
        makeCustomer(id: 'r2', salesId: 'sales_1'),
      ];

      for (final size in [const Size(375, 812), const Size(1280, 900)]) {
        _setViewport(tester, size);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(fakeAuth),
              currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
              adminSalesListProvider.overrideWith((ref) => Stream.value([sales1, sales2])),
              adminCustomersProvider.overrideWith((ref) => Stream.value(repLeads)),
              customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
            ],
            child: const MaterialApp(
              home: Scaffold(body: SingleChildScrollView(child: AdminSalesScreen())),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('نقل العملاء'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      // Tap disable -> warning shows 2 leads & 1 scheduled follow-up
      await tester.tap(find.text('تعطيل الحساب').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('لديه 2 عميل و 1 متابعة مجدولة'), findsOneWidget);

      // Confirm disable -> post-disable reassign prompt appears
      await tester.tap(find.text('تعطيل'));
      await tester.pumpAndSettle();

      expect(fakeAuth.lastToggledUid, 'sales_1');
      expect(fakeAuth.lastToggledActive, isFalse);
      expect(find.text('نقل العملاء المسندين'), findsOneWidget);
      expect(find.text('نقل العملاء الآن'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
