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
import 'package:propertflow/features/customers/presentation/customer_details_screen.dart';
import 'package:propertflow/features/customers/presentation/widgets/reassign_lead_dialog.dart';
import 'package:propertflow/features/dashboard/presentation/admin_dashboard.dart';
import 'package:propertflow/features/dashboard/presentation/sales_dashboard.dart';
import 'package:propertflow/features/notifications/data/notification_repository.dart';
import 'package:propertflow/features/notifications/domain/app_notification_model.dart';
import 'package:propertflow/features/notifications/presentation/notifications_screen.dart';
import 'package:propertflow/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:propertflow/features/properties/data/property_repository.dart';
import 'package:propertflow/features/properties/domain/property_models.dart';

class _FakeNotificationRepository extends Fake
    implements NotificationRepository {
  final List<AppNotification> markedRead = [];
  final List<AppNotification> dismissed = [];
  List<AppNotification>? lastMarkAllUnread;
  Object? nextError;

  @override
  Future<void> markAsRead({
    required AppNotification notification,
    required String companyId,
    required String recipientId,
  }) async {
    if (nextError != null) throw nextError!;
    markedRead.add(notification);
  }

  @override
  Future<void> dismissNotification({
    required AppNotification notification,
    required String companyId,
    required String recipientId,
  }) async {
    if (nextError != null) throw nextError!;
    dismissed.add(notification);
  }

  @override
  Future<void> markAllAsRead({
    required List<AppNotification> unread,
    required String companyId,
    required String recipientId,
  }) async {
    if (nextError != null) throw nextError!;
    lastMarkAllUnread = List.of(unread);
  }
}

class _FakeCustomerRepository extends Fake implements CustomerRepository {
  BulkReassignResult nextBulkResult = const BulkReassignResult(
    succeededCount: 2,
    failedCustomerIds: [],
    notificationFailureCount: 2,
  );

  @override
  Future<String?> resolveSalesName(String salesId) async {
    if (salesId == 'sales_1') return 'أحمد علي';
    if (salesId == 'admin_1') return 'سارة المدير';
    return null;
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
    return nextBulkResult;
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
  final fixedNow = DateTime.utc(2026, 6, 15, 12, 0);

  final adminUser = AppUser(
    uid: 'admin_1',
    name: 'سارة المدير',
    email: 'admin@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleAdmin,
    isActive: true,
    createdAt: fixedNow.subtract(const Duration(days: 30)),
  );

  final sales1 = AppUser(
    uid: 'sales_1',
    name: 'أحمد علي',
    email: 's1@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: fixedNow.subtract(const Duration(days: 20)),
  );

  final sales2 = AppUser(
    uid: 'sales_2',
    name: 'منى حسن',
    email: 's2@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: fixedNow.subtract(const Duration(days: 15)),
  );

  final inactiveUser = sales1.copyWith(isActive: false);

  Customer makeCustomer({
    required String id,
    String name = 'عميل تجريبي',
    String salesId = 'sales_1',
    String status = AppConstants.statusFollowUp,
    DateTime? nextFollowUpAt,
    String? followUpType = AppConstants.followUpCall,
    String? followUpNote,
    bool isArchived = false,
  }) {
    return Customer(
      id: id,
      companyId: 'comp_1',
      name: name,
      phone: '01012345678',
      phoneNormalized: '201012345678',
      salesId: salesId,
      status: status,
      price: 1500000,
      nextFollowUpAt: nextFollowUpAt,
      followUpType: followUpType,
      followUpNote: followUpNote,
      isArchived: isArchived,
      createdAt: fixedNow.subtract(const Duration(days: 5)),
      updatedAt: fixedNow.subtract(const Duration(days: 1)),
    );
  }

  AppNotification makeNotif({
    required String id,
    String recipientId = 'sales_1',
    String type = AppConstants.notifReassigned,
    String customerId = 'cust_1',
    String title = 'تم نقل عميل إليك: عميل 1',
    String body = 'قام سارة المدير بنقل العميل إليك',
    bool isRead = false,
    bool isDismissed = false,
    DateTime? createdAt,
    bool isDerived = false,
  }) {
    return AppNotification(
      id: id,
      companyId: 'comp_1',
      recipientId: recipientId,
      type: type,
      customerId: customerId,
      title: title,
      body: body,
      isRead: isRead,
      isDismissed: isDismissed,
      createdAt: createdAt ?? fixedNow,
      isDerived: isDerived,
    );
  }

  group('Constants & AppNotification model (Feature 4)', () {
    test('registers notification constants, labels, colors, icons, and caps', () {
      expect(AppConstants.colNotifications, 'notifications');
      expect(AppConstants.maxNotificationTitleLength, 120);
      expect(AppConstants.maxNotificationBodyLength, 400);
      expect(
        AppConstants.allNotificationTypes,
        const [
          AppConstants.notifReassigned,
          AppConstants.notifFollowUpApproaching,
          AppConstants.notifFollowUpOverdue,
        ],
      );
      for (final type in AppConstants.allNotificationTypes) {
        expect(AppConstants.notificationTypeLabel(type), isNotEmpty);
        expect(AppConstants.notificationTypeColor(type), isA<Color>());
        expect(AppConstants.notificationTypeIcon(type), isA<IconData>());
      }
    });

    test('deterministic ID builders match contract and reject invalid type', () {
      expect(
        AppNotification.buildReassignedId(
          recipientId: 'sales_1',
          customerId: 'cust_9',
          updatedAtMs: 1700000000000,
        ),
        'reassigned_sales_1_cust_9_1700000000000',
      );
      expect(
        AppNotification.buildFollowUpId(
          type: AppConstants.notifFollowUpApproaching,
          recipientId: 'sales_1',
          customerId: 'cust_9',
          nextFollowUpAtMs: 1700000100000,
        ),
        'fu_approaching_sales_1_cust_9_1700000100000',
      );
      expect(
        AppNotification.buildFollowUpId(
          type: AppConstants.notifFollowUpOverdue,
          recipientId: 'sales_1',
          customerId: 'cust_9',
          nextFollowUpAtMs: 1700000200000,
        ),
        'fu_overdue_sales_1_cust_9_1700000200000',
      );
      expect(
        () => AppNotification.buildFollowUpId(
          type: AppConstants.notifReassigned,
          recipientId: 'sales_1',
          customerId: 'cust_9',
          nextFollowUpAtMs: 123,
        ),
        throwsArgumentError,
      );
    });

    test('fromMap handles malformed/missing fields safely', () {
      final parsed = AppNotification.fromMap('n_bad', {
        'companyId': 123,
        'recipientId': null,
        'type': 'unknown',
        'customerId': 'c1',
        'title': 'عنوان',
        'body': 'تفاصيل',
        'isRead': 'yes',
        'isDismissed': 1,
        'readAt': 'invalid',
        'createdAt': Timestamp.fromDate(fixedNow),
      });
      expect(parsed.id, 'n_bad');
      expect(parsed.companyId, '');
      expect(parsed.recipientId, '');
      expect(parsed.type, AppConstants.notifFollowUpApproaching);
      expect(parsed.customerId, 'c1');
      expect(parsed.isRead, isFalse);
      expect(parsed.isDismissed, isFalse);
      expect(parsed.readAt, isNull);
      expect(parsed.createdAt.toUtc(), fixedNow);
      expect(parsed.isDerived, isFalse);
    });

    test('toCreateMap emits exact 10-key allowlist with consistent readAt', () {
      final unreadMap = makeNotif(id: 'n1', isRead: false).toCreateMap();
      expect(
        unreadMap.keys.toSet(),
        {
          'companyId',
          'recipientId',
          'type',
          'customerId',
          'title',
          'body',
          'isRead',
          'isDismissed',
          'readAt',
          'createdAt',
        },
      );
      expect(unreadMap['isRead'], isFalse);
      expect(unreadMap['isDismissed'], isFalse);
      expect(unreadMap['readAt'], isNull);
      expect(unreadMap['createdAt'], isA<FieldValue>());

      final dismissedMap = makeNotif(
        id: 'n2',
        isRead: false,
        isDismissed: true,
      ).toCreateMap();
      expect(dismissedMap['isRead'], isTrue);
      expect(dismissedMap['isDismissed'], isTrue);
      expect(dismissedMap['readAt'], isA<FieldValue>());
    });
  });

  group('deriveFollowUpNotifications & mergeNotifications', () {
    test('derives only approaching (<=24h) and overdue for owned active leads', () {
      final dueNow = fixedNow;
      final dueIn24h = fixedNow.add(const Duration(hours: 24));
      final dueIn25h = fixedNow.add(const Duration(hours: 25));
      final overdue = fixedNow.subtract(const Duration(hours: 2));

      final customers = [
        makeCustomer(
          id: 'c_overdue',
          name: 'عميل متأخر',
          nextFollowUpAt: overdue,
          followUpNote: 'اتصال مهم',
        ),
        makeCustomer(
          id: 'c_now',
          name: 'عميل الآن',
          nextFollowUpAt: dueNow,
          followUpType: AppConstants.followUpWhatsapp,
        ),
        makeCustomer(
          id: 'c_boundary',
          name: 'عميل 24 ساعة',
          nextFollowUpAt: dueIn24h,
        ),
        makeCustomer(
          id: 'c_far',
          name: 'عميل بعيد',
          nextFollowUpAt: dueIn25h,
        ),
        makeCustomer(
          id: 'c_archived',
          name: 'عميل مؤرشف',
          nextFollowUpAt: overdue,
          isArchived: true,
        ),
        makeCustomer(
          id: 'c_closed',
          name: 'عميل مغلق',
          status: AppConstants.statusClosed,
          nextFollowUpAt: overdue,
        ),
        makeCustomer(
          id: 'c_lost',
          name: 'عميل خاسر',
          status: AppConstants.statusLost,
          nextFollowUpAt: dueIn24h,
        ),
        makeCustomer(
          id: 'c_other',
          name: 'عميل لموظف آخر',
          salesId: 'sales_2',
          nextFollowUpAt: overdue,
        ),
        makeCustomer(
          id: 'c_none',
          name: 'بدون متابعة',
          nextFollowUpAt: null,
        ),
      ];

      final first = NotificationRepository.deriveFollowUpNotifications(
        customers: customers,
        recipientId: 'sales_1',
        now: fixedNow,
      );
      final second = NotificationRepository.deriveFollowUpNotifications(
        customers: customers,
        recipientId: 'sales_1',
        now: fixedNow,
      );

      expect(first.map((n) => n.customerId).toSet(), {'c_overdue', 'c_now', 'c_boundary'});
      expect(first.map((n) => n.id).toList(), second.map((n) => n.id).toList());
      expect(
        first.firstWhere((n) => n.customerId == 'c_overdue').type,
        AppConstants.notifFollowUpOverdue,
      );
      expect(
        first.firstWhere((n) => n.customerId == 'c_now').type,
        AppConstants.notifFollowUpApproaching,
      );
      expect(
        first.firstWhere((n) => n.customerId == 'c_boundary').type,
        AppConstants.notifFollowUpApproaching,
      );
      expect(first.every((n) => n.isDerived && !n.isRead && !n.isDismissed), isTrue);
      expect(
        first.firstWhere((n) => n.customerId == 'c_overdue').body,
        contains('اتصال مهم'),
      );
    });

    test('clamps long title and body to Firestore rules limits', () {
      final customer = makeCustomer(
        id: 'c_long',
        name: 'ع' * 200,
        nextFollowUpAt: fixedNow.subtract(const Duration(minutes: 5)),
        followUpNote: 'م' * 600,
      );
      final result = NotificationRepository.deriveFollowUpNotifications(
        customers: [customer],
        recipientId: 'sales_1',
        now: fixedNow,
      );
      expect(result.single.title.length, lessThanOrEqualTo(120));
      expect(result.single.body.length, lessThanOrEqualTo(400));
    });

    test('mergeNotifications keeps read/dismissed across restarts and shows rescheduled follow-ups as new unread', () {
      final oldDue = fixedNow.subtract(const Duration(hours: 3));
      final rescheduledDue = fixedNow.add(const Duration(hours: 4));

      final readDerivedId = AppNotification.buildFollowUpId(
        type: AppConstants.notifFollowUpOverdue,
        recipientId: 'sales_1',
        customerId: 'c_read',
        nextFollowUpAtMs: oldDue.millisecondsSinceEpoch,
      );
      final dismissedDerivedId = AppNotification.buildFollowUpId(
        type: AppConstants.notifFollowUpOverdue,
        recipientId: 'sales_1',
        customerId: 'c_dismissed',
        nextFollowUpAtMs: oldDue.millisecondsSinceEpoch,
      );

      final persisted = [
        makeNotif(
          id: readDerivedId,
          type: AppConstants.notifFollowUpOverdue,
          customerId: 'c_read',
          isRead: true,
          createdAt: oldDue,
        ),
        makeNotif(
          id: dismissedDerivedId,
          type: AppConstants.notifFollowUpOverdue,
          customerId: 'c_dismissed',
          isRead: true,
          isDismissed: true,
          createdAt: oldDue,
        ),
        makeNotif(
          id: 'reassigned_sales_1_c1_100',
          type: AppConstants.notifReassigned,
          customerId: 'c1',
          isRead: false,
          createdAt: fixedNow,
        ),
      ];

      final derived = NotificationRepository.deriveFollowUpNotifications(
        customers: [
          makeCustomer(id: 'c_read', nextFollowUpAt: oldDue),
          makeCustomer(id: 'c_dismissed', nextFollowUpAt: oldDue),
          makeCustomer(id: 'c_resched', nextFollowUpAt: rescheduledDue),
        ],
        recipientId: 'sales_1',
        now: fixedNow,
      );

      final merged = NotificationRepository.mergeNotifications(
        persisted: persisted,
        derived: derived,
      );

      // No duplicates, dismissed hidden, read stays read, rescheduled is unread
      final ids = merged.map((n) => n.id).toList();
      expect(ids.length, ids.toSet().length);
      expect(ids, isNot(contains(dismissedDerivedId)));
      expect(merged.firstWhere((n) => n.id == readDerivedId).isRead, isTrue);
      expect(
        merged.firstWhere((n) => n.customerId == 'c_resched').isRead,
        isFalse,
      );
      expect(
        merged.firstWhere((n) => n.id == 'reassigned_sales_1_c1_100').isRead,
        isFalse,
      );
      // Verify descending sort order
      expect(merged.first.customerId, 'c_resched');

      // Repeating merge simulates stream refresh with zero duplicates
      final mergedAgain = NotificationRepository.mergeNotifications(
        persisted: persisted,
        derived: derived,
      );
      expect(mergedAgain.map((n) => n.id).toList(), ids);
    });
  });

  group('Riverpod providers (Admin vs Sales ownership & inactive guard)', () {
    test('Admin badge counts reassigned to Admin + Admin own follow-ups only', () async {
      final container = ProviderContainer(
        overrides: [
          notificationNowProvider.overrideWithValue(() => fixedNow),
          currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
          rawNotificationsProvider.overrideWith(
            (ref) => Stream.value([
              makeNotif(
                id: 'reassigned_admin_1_c1_10',
                recipientId: 'admin_1',
                customerId: 'c1',
                isRead: false,
              ),
              makeNotif(
                id: 'reassigned_admin_1_c2_10',
                recipientId: 'admin_1',
                customerId: 'c2',
                isRead: true,
              ),
            ]),
          ),
          adminCustomersProvider.overrideWith(
            (ref) => Stream.value([
              makeCustomer(
                id: 'c_admin_due',
                salesId: 'admin_1',
                nextFollowUpAt: fixedNow.add(const Duration(hours: 2)),
              ),
              makeCustomer(
                id: 'c_sales_due',
                salesId: 'sales_1',
                nextFollowUpAt: fixedNow.subtract(const Duration(hours: 1)),
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final mergedSub = container.listen(mergedNotificationsProvider, (_, __) {});
      addTearDown(mergedSub.close);

      // Pump async stream subscriptions
      await container.read(currentUserProfileProvider.future);
      await container.read(rawNotificationsProvider.future);
      await container.read(adminCustomersProvider.future);
      await Future<void>.delayed(Duration.zero);

      final merged = container.read(mergedNotificationsProvider).requireValue;
      expect(merged.length, 3); // 2 persisted + 1 admin follow-up (NOT sales_1's)
      expect(merged.any((n) => n.customerId == 'c_sales_due'), isFalse);
      expect(container.read(unreadNotificationsCountProvider), 2);
    });

    test('Inactive user gets empty notifications and 0 badge', () async {
      final container = ProviderContainer(
        overrides: [
          currentUserProfileProvider.overrideWith((ref) => Stream.value(inactiveUser)),
          rawNotificationsProvider.overrideWith(
            (ref) => Stream.value([makeNotif(id: 'n1', isRead: false)]),
          ),
          salesCustomersProvider.overrideWith(
            (ref) => Stream.value([
              makeCustomer(
                id: 'c1',
                nextFollowUpAt: fixedNow.subtract(const Duration(hours: 1)),
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(currentUserProfileProvider.future);
      expect(container.read(mergedNotificationsProvider).requireValue, isEmpty);
      expect(container.read(unreadNotificationsCountProvider), 0);
    });
  });

  group('NotificationBellButton & NotificationsScreen widgets', () {
    testWidgets('Bell hides badge at 0, shows count, caps at 99+, opens NotificationsScreen', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final fakeNotifRepo = _FakeNotificationRepository();

      // 0 unread -> badge hidden
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            rawNotificationsProvider.overrideWith((ref) => Stream.value(const [])),
            salesCustomersProvider.overrideWith((ref) => Stream.value(const [])),
            notificationRepositoryProvider.overrideWithValue(fakeNotifRepo),
          ],
          child: MaterialApp(
            home: Scaffold(appBar: AppBar(actions: const [NotificationBellButton()])),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final badge0 = tester.widget<Badge>(find.byType(Badge));
      expect(badge0.isLabelVisible, isFalse);

      // 105 unread -> '99+'
      final manyUnread = List.generate(
        105,
        (i) => makeNotif(
          id: 'n_$i',
          customerId: 'c_$i',
          isRead: false,
          createdAt: fixedNow.subtract(Duration(minutes: i)),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            rawNotificationsProvider.overrideWith((ref) => Stream.value(manyUnread)),
            salesCustomersProvider.overrideWith((ref) => Stream.value(const [])),
            notificationRepositoryProvider.overrideWithValue(fakeNotifRepo),
          ],
          child: MaterialApp(
            home: Scaffold(appBar: AppBar(actions: const [NotificationBellButton()])),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('99+'), findsOneWidget);

      await tester.tap(find.byType(NotificationBellButton));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsOneWidget);
      expect(find.text(AppConstants.msgNotificationsTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('NotificationsScreen filters, mark read, dismiss, mark all read, and tap navigation at 375x812 & 1280x900', (tester) async {
      final overdueCustomer = makeCustomer(
        id: 'c_overdue',
        name: 'عميل متابعة متأخرة',
        nextFollowUpAt: fixedNow.subtract(const Duration(hours: 2)),
      );
      final reassignedUnread = makeNotif(
        id: 'reassigned_sales_1_c1_1',
        type: AppConstants.notifReassigned,
        customerId: 'c_1',
        title: 'تم نقل عميل إليك: عميل منقول',
        isRead: false,
        createdAt: fixedNow,
      );
      final reassignedRead = makeNotif(
        id: 'reassigned_sales_1_c2_2',
        type: AppConstants.notifReassigned,
        customerId: 'c_2',
        title: 'إشعار مقروء مسبقاً',
        isRead: true,
        createdAt: fixedNow.subtract(const Duration(days: 1)),
      );

      for (final size in const [Size(375, 812), Size(1280, 900)]) {
        _setViewport(tester, size);
        final fakeNotifRepo = _FakeNotificationRepository();
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              notificationNowProvider.overrideWithValue(() => fixedNow),
              currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
              rawNotificationsProvider.overrideWith(
                (ref) => Stream.value([reassignedUnread, reassignedRead]),
              ),
              salesCustomersProvider.overrideWith(
                (ref) => Stream.value([overdueCustomer]),
              ),
              customerByIdProvider('c_1').overrideWith(
                (ref) => Stream.value(
                  makeCustomer(id: 'c_1', name: 'عميل منقول'),
                ),
              ),
              customerActivitiesProvider('c_1').overrideWith(
                (ref) => Stream.value(const <CustomerActivity>[]),
              ),
              notificationRepositoryProvider.overrideWithValue(fakeNotifRepo),
              customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
            ],
            child: const MaterialApp(home: NotificationsScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Verify all 3 items visible initially (scroll if needed on compact 375x812)
        expect(find.text('تم نقل عميل إليك: عميل منقول'), findsOneWidget);
        expect(find.text('متابعة متأخرة: عميل متابعة متأخرة'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('إشعار مقروء مسبقاً'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('إشعار مقروء مسبقاً'), findsOneWidget);

        // Filter: غير مقروء
        await tester.tap(find.text('غير مقروء (2)'));
        await tester.pumpAndSettle();
        expect(find.text('تم نقل عميل إليك: عميل منقول'), findsOneWidget);
        expect(find.text('متابعة متأخرة: عميل متابعة متأخرة'), findsOneWidget);
        expect(find.text('إشعار مقروء مسبقاً'), findsNothing);

        // Filter: نقل العملاء
        await tester.tap(find.text('نقل العملاء'));
        await tester.pumpAndSettle();
        expect(find.text('تم نقل عميل إليك: عميل منقول'), findsOneWidget);
        expect(find.text('متابعة متأخرة: عميل متابعة متأخرة'), findsNothing);

        // Filter: المتابعات
        await tester.tap(find.text('المتابعات'));
        await tester.pumpAndSettle();
        expect(find.text('متابعة متأخرة: عميل متابعة متأخرة'), findsOneWidget);
        expect(find.text('تم نقل عميل إليك: عميل منقول'), findsNothing);

        // Back to الكل
        await tester.tap(find.text('الكل'));
        await tester.pumpAndSettle();

        // Mark all as read sends ONLY the 2 unread notifications
        await tester.tap(find.text(AppConstants.msgMarkAllRead));
        await tester.pumpAndSettle();
        expect(fakeNotifRepo.lastMarkAllUnread?.length, 2);
        expect(
          fakeNotifRepo.lastMarkAllUnread?.any((n) => n.id == reassignedRead.id),
          isFalse,
        );

        // Per-item mark-read on first unread icon button
        await tester.tap(find.byTooltip(AppConstants.msgMarkAsRead).first);
        await tester.pumpAndSettle();
        expect(fakeNotifRepo.markedRead.length, 1);

        // Per-item dismiss
        await tester.tap(find.byTooltip(AppConstants.msgDismissNotification).first);
        await tester.pumpAndSettle();
        expect(fakeNotifRepo.dismissed.length, 1);

        // Tap reassigned unread card -> marks read & navigates to CustomerDetailsScreen(customerId: 'c_1')
        await tester.tap(find.text('تم نقل عميل إليك: عميل منقول'));
        await tester.pumpAndSettle();
        expect(find.byType(CustomerDetailsScreen), findsOneWidget);
        expect(find.text('عميل منقول'), findsWidgets);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('NotificationsScreen handles empty, error+retry, and action error SnackBar', (tester) async {
      _setViewport(tester, const Size(375, 812));

      // Empty
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            rawNotificationsProvider.overrideWith((ref) => Stream.value(const [])),
            salesCustomersProvider.overrideWith((ref) => Stream.value(const [])),
          ],
          child: const MaterialApp(home: NotificationsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppConstants.msgNoNotifications), findsOneWidget);

      // Error state + retry button
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            rawNotificationsProvider.overrideWith(
              (ref) => Stream.error(StateError('boom')),
            ),
            salesCustomersProvider.overrideWith((ref) => Stream.value(const [])),
          ],
          child: const MaterialApp(home: NotificationsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppConstants.msgGenericError), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);

      // Action failure SnackBar
      final failingRepo = _FakeNotificationRepository()
        ..nextError = StateError('write failed');
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            rawNotificationsProvider.overrideWith(
              (ref) => Stream.value([makeNotif(id: 'n_err', isRead: false)]),
            ),
            salesCustomersProvider.overrideWith((ref) => Stream.value(const [])),
            notificationRepositoryProvider.overrideWithValue(failingRepo),
          ],
          child: const MaterialApp(home: NotificationsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(AppConstants.msgMarkAsRead));
      await tester.pumpAndSettle();
      expect(find.text(AppConstants.msgNotificationActionFailed), findsOneWidget);
    });
  });

  group('Dashboards bell, CustomerDetailsScreen(customerId), and bulk warning', () {
    testWidgets('AdminDashboard & SalesDashboard render bell cleanly at 375x812 with owned badge counts', (tester) async {
      _setViewport(tester, const Size(375, 812));

      // AdminDashboard: 1 reassigned to admin + 1 admin follow-up = 2 (sales_1 follow-up ignored!)
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            notificationNowProvider.overrideWithValue(() => fixedNow),
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminCustomersProvider.overrideWith(
              (ref) => Stream.value([
                makeCustomer(
                  id: 'c_adm',
                  salesId: 'admin_1',
                  nextFollowUpAt: fixedNow.add(const Duration(hours: 3)),
                ),
                makeCustomer(
                  id: 'c_s1',
                  salesId: 'sales_1',
                  nextFollowUpAt: fixedNow.subtract(const Duration(hours: 1)),
                ),
              ]),
            ),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1])),
            projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
            rawNotificationsProvider.overrideWith(
              (ref) => Stream.value([
                makeNotif(id: 'r_adm', recipientId: 'admin_1', isRead: false),
              ]),
            ),
            customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
          ],
          child: const MaterialApp(home: AdminDashboard()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NotificationBellButton), findsOneWidget);
      final adminBadge = tester.widget<Badge>(find.byType(Badge));
      expect(adminBadge.isLabelVisible, isTrue);
      expect(find.text('2'), findsWidgets);
      expect(tester.takeException(), isNull);

      // SalesDashboard: 1 owned overdue follow-up = 1
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            notificationNowProvider.overrideWithValue(() => fixedNow),
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            salesCustomersProvider.overrideWith(
              (ref) => Stream.value([
                makeCustomer(
                  id: 'c_s1',
                  salesId: 'sales_1',
                  nextFollowUpAt: fixedNow.subtract(const Duration(hours: 1)),
                ),
              ]),
            ),
            rawNotificationsProvider.overrideWith((ref) => Stream.value(const [])),
            customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
          ],
          child: const MaterialApp(home: SalesDashboard()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NotificationBellButton), findsOneWidget);
      final salesBadge = tester.widget<Badge>(find.byType(Badge));
      expect(salesBadge.isLabelVisible, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CustomerDetailsScreen loads via customerId, handles missing & permission-denied', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final live = makeCustomer(id: 'cust_direct', name: 'عميل من إشعار');

      // Direct load via customerId
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerByIdProvider('cust_direct').overrideWith((ref) => Stream.value(live)),
            customerActivitiesProvider('cust_direct').overrideWith(
              (ref) => Stream.value(const <CustomerActivity>[]),
            ),
            customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
          ],
          child: const MaterialApp(
            home: CustomerDetailsScreen(customerId: 'cust_direct'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('عميل من إشعار'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Missing doc
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerByIdProvider('cust_missing').overrideWith((ref) => Stream.value(null)),
          ],
          child: const MaterialApp(
            home: CustomerDetailsScreen(customerId: 'cust_missing'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('تم نقل العميل أو لم تعد تملك صلاحية الوصول إليه'),
        findsOneWidget,
      );

      // permission-denied error
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            customerByIdProvider('cust_denied').overrideWith(
              (ref) => Stream.error(
                FirebaseException(
                  plugin: 'cloud_firestore',
                  code: 'permission-denied',
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: CustomerDetailsScreen(customerId: 'cust_denied'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('تم نقل العميل أو لم تعد تملك صلاحية الوصول إليه'),
        findsOneWidget,
      );
    });

    testWidgets('ReassignLeadDialog shows non-fatal notification warning without claiming reassign failed', (tester) async {
      _setViewport(tester, const Size(1280, 900));
      final fakeRepo = _FakeCustomerRepository();
      final customers = [
        makeCustomer(id: 'c1', name: 'عميل 1', salesId: 'sales_1'),
        makeCustomer(id: 'c2', name: 'عميل 2', salesId: 'sales_1'),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1, sales2])),
            customerRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp(
            home: Scaffold(body: ReassignLeadDialog(customers: customers)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('منى حسن').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد النقل'));
      await tester.pumpAndSettle();

      expect(find.text('اكتمل النقل الجماعي'), findsOneWidget);
      expect(find.text(AppConstants.msgReassignNotificationFailed), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
