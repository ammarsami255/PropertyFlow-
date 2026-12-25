import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/features/analytics/domain/team_analytics_models.dart';
import 'package:propertflow/features/analytics/domain/team_analytics_service.dart';
import 'package:propertflow/features/analytics/presentation/team_analytics_screen.dart';
import 'package:propertflow/features/auth/data/auth_repository.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';
import 'package:propertflow/features/dashboard/presentation/admin_dashboard.dart';
import 'package:propertflow/features/dashboard/presentation/sales_dashboard.dart';
import 'package:propertflow/features/notifications/data/notification_repository.dart';
import 'package:propertflow/features/notifications/domain/app_notification_model.dart';
import 'package:propertflow/features/properties/data/property_repository.dart';
import 'package:propertflow/features/properties/domain/property_models.dart';

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  final now = DateTime(2026, 6, 15, 12, 0);

  final adminUser = AppUser(
    uid: 'admin_1',
    name: 'سارة المدير',
    email: 'admin@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleAdmin,
    isActive: true,
    createdAt: now.subtract(const Duration(days: 120)),
  );

  final sales1 = AppUser(
    uid: 'sales_1',
    name: 'أحمد علي',
    email: 's1@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: now.subtract(const Duration(days: 100)),
  );

  final salesInactive = AppUser(
    uid: 'sales_2',
    name: 'منى حسن',
    email: 's2@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: false,
    createdAt: now.subtract(const Duration(days: 90)),
  );

  final analyticsUsers = <AnalyticsUserRef>[
    AnalyticsUserRef(
      uid: adminUser.uid,
      displayName: adminUser.name,
      isActive: adminUser.isActive,
    ),
    AnalyticsUserRef(
      uid: sales1.uid,
      displayName: sales1.name,
      isActive: sales1.isActive,
    ),
    AnalyticsUserRef(
      uid: salesInactive.uid,
      displayName: salesInactive.name,
      isActive: salesInactive.isActive,
    ),
  ];

  final usersById = {for (final u in analyticsUsers) u.uid: u};

  Customer makeCustomer({
    required String id,
    String name = 'عميل',
    String salesId = 'sales_1',
    String status = AppConstants.statusFresh,
    double price = 1000000,
    String? leadSource,
    String? lostReason,
    bool isArchived = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? firstContactedAt,
    DateTime? closedAt,
    DateTime? lostAt,
  }) {
    final created = createdAt ?? now.subtract(const Duration(days: 2));
    return Customer(
      id: id,
      companyId: 'comp_1',
      name: name,
      phone: '01012345678',
      phoneNormalized: '201012345678',
      salesId: salesId,
      status: status,
      price: price,
      leadSource: leadSource,
      lostReason: lostReason,
      isArchived: isArchived,
      firstContactedAt: firstContactedAt,
      closedAt: closedAt,
      lostAt: lostAt,
      createdAt: created,
      updatedAt: updatedAt ?? created,
    );
  }

  group('Customer forward-only timestamps (Feature 5)', () {
    test('fromMap, toMap, and copyWith handle forward-only timestamps safely',
        () {
      final tCreated = DateTime(2026, 6, 10, 9, 0);
      final tFirst = DateTime(2026, 6, 10, 10, 30);
      final tClosed = DateTime(2026, 6, 12, 14, 0);
      final tLost = DateTime(2026, 6, 13, 16, 0);

      // Legacy document missing all three timestamps
      final legacy = Customer.fromMap('leg_1', {
        'companyId': 'comp_1',
        'name': 'عميل قديم',
        'phone': '01012345678',
        'phoneNormalized': '201012345678',
        'salesId': 'sales_1',
        'status': AppConstants.statusClosed,
        'price': 500000,
        'createdAt': Timestamp.fromDate(tCreated),
        'updatedAt': Timestamp.fromDate(tCreated),
      });
      expect(legacy.firstContactedAt, isNull);
      expect(legacy.closedAt, isNull);
      expect(legacy.lostAt, isNull);
      expect(legacy.toMap().containsKey('firstContactedAt'), isFalse);
      expect(legacy.toMap().containsKey('closedAt'), isFalse);
      expect(legacy.toMap().containsKey('lostAt'), isFalse);

      // Stamp firstContactedAt via copyWith when previously null
      final contacted = legacy.copyWith(firstContactedAt: tFirst);
      expect(contacted.firstContactedAt, tFirst);

      // Write-once: subsequent copyWith cannot overwrite firstContactedAt
      final overwritten =
          contacted.copyWith(firstContactedAt: tFirst.add(const Duration(hours: 5)));
      expect(overwritten.firstContactedAt, tFirst);

      // Round-trip closedAt and lostAt through toMap/fromMap
      final stamped = contacted.copyWith(closedAt: tClosed, lostAt: tLost);
      final roundTrip = Customer.fromMap('leg_1', stamped.toMap());
      expect(roundTrip.firstContactedAt, tFirst);
      expect(roundTrip.closedAt, tClosed);
      expect(roundTrip.lostAt, tLost);

      // Explicit clearClosedAt / clearLostAt flags clear cleanly while keeping firstContactedAt
      final cleared = roundTrip.copyWith(clearClosedAt: true, clearLostAt: true);
      expect(cleared.firstContactedAt, tFirst);
      expect(cleared.closedAt, isNull);
      expect(cleared.lostAt, isNull);
    });

    test('buildSafeUpdateMap stamps forward-only timestamps on transitions without backfilling legacy',
        () {
      final fresh = makeCustomer(
        id: 'c_fresh',
        status: AppConstants.statusFresh,
      );

      // fresh -> contacted stamps firstContactedAt
      final toContacted = CustomerRepository.buildSafeUpdateMap(
        updated: fresh.copyWith(status: AppConstants.statusContacted),
        baseline: fresh,
        current: fresh,
      );
      expect(toContacted['firstContactedAt'], isA<FieldValue>());
      expect(toContacted.containsKey('closedAt'), isFalse);
      expect(toContacted.containsKey('lostAt'), isFalse);

      // fresh -> closed stamps both firstContactedAt and closedAt
      final toClosed = CustomerRepository.buildSafeUpdateMap(
        updated: fresh.copyWith(status: AppConstants.statusClosed),
        baseline: fresh,
        current: fresh,
      );
      expect(toClosed['firstContactedAt'], isA<FieldValue>());
      expect(toClosed['closedAt'], isA<FieldValue>());
      expect(toClosed.containsKey('lostAt'), isFalse);

      // fresh -> lost stamps lostAt (and NOT firstContactedAt)
      final toLost = CustomerRepository.buildSafeUpdateMap(
        updated: fresh.copyWith(
          status: AppConstants.statusLost,
          lostReason: AppConstants.lostReasonPriceTooHigh,
        ),
        baseline: fresh,
        current: fresh,
      );
      expect(toLost.containsKey('firstContactedAt'), isFalse);
      expect(toLost['lostAt'], isA<FieldValue>());
      expect(toLost.containsKey('closedAt'), isFalse);

      // Legacy contacted (no firstContactedAt) -> interested does NOT backfill firstContactedAt
      final legacyContacted = makeCustomer(
        id: 'c_leg_contacted',
        status: AppConstants.statusContacted,
      );
      final legToInterested = CustomerRepository.buildSafeUpdateMap(
        updated: legacyContacted.copyWith(status: AppConstants.statusInterested),
        baseline: legacyContacted,
        current: legacyContacted,
      );
      expect(legToInterested.containsKey('firstContactedAt'), isFalse);

      // closed -> follow_up deletes closedAt
      final closed = makeCustomer(
        id: 'c_closed',
        status: AppConstants.statusClosed,
        firstContactedAt: now.subtract(const Duration(days: 1)),
        closedAt: now,
      );
      final reopened = CustomerRepository.buildSafeUpdateMap(
        updated: closed.copyWith(status: AppConstants.statusFollowUp),
        baseline: closed,
        current: closed,
      );
      expect(reopened['closedAt'], isA<FieldValue>());
      expect(reopened.containsKey('firstContactedAt'), isFalse);

      // closed -> lost sets lostAt and deletes closedAt
      final closedToLost = CustomerRepository.buildSafeUpdateMap(
        updated: closed.copyWith(
          status: AppConstants.statusLost,
          lostReason: AppConstants.lostReasonLocation,
        ),
        baseline: closed,
        current: closed,
      );
      expect(closedToLost['lostAt'], isA<FieldValue>());
      expect(closedToLost['closedAt'], isA<FieldValue>());

      // confirmedContactActivityTypes excludes attempts and notes
      expect(
        CustomerRepository.confirmedContactActivityTypes,
        const {
          AppConstants.activityCall,
          AppConstants.activityWhatsapp,
          AppConstants.activitySiteVisit,
          AppConstants.activityMeeting,
        },
      );
      expect(
        CustomerRepository.confirmedContactActivityTypes
            .contains(AppConstants.activityCallAttempt),
        isFalse,
      );
      expect(
        CustomerRepository.confirmedContactActivityTypes
            .contains(AppConstants.activityWhatsappAttempt),
        isFalse,
      );
      expect(
        CustomerRepository.confirmedContactActivityTypes
            .contains(AppConstants.activityNote),
        isFalse,
      );

      // shouldStampFirstContactOnActivity only stamps fresh leads lacking firstContactedAt
      for (final type in CustomerRepository.confirmedContactActivityTypes) {
        expect(
          CustomerRepository.shouldStampFirstContactOnActivity(
            liveCustomer: fresh,
            activityType: type,
          ),
          isTrue,
        );
      }
      expect(
        CustomerRepository.shouldStampFirstContactOnActivity(
          liveCustomer: fresh,
          activityType: AppConstants.activityCallAttempt,
        ),
        isFalse,
      );
      expect(
        CustomerRepository.shouldStampFirstContactOnActivity(
          liveCustomer: fresh,
          activityType: AppConstants.activityWhatsappAttempt,
        ),
        isFalse,
      );
      expect(
        CustomerRepository.shouldStampFirstContactOnActivity(
          liveCustomer: fresh,
          activityType: AppConstants.activityNote,
        ),
        isFalse,
      );
      expect(
        CustomerRepository.shouldStampFirstContactOnActivity(
          liveCustomer: fresh.copyWith(firstContactedAt: now),
          activityType: AppConstants.activityCall,
        ),
        isFalse,
      );
      // Legacy already-contacted / closed / lost leads MUST NOT be stamped
      for (final nonFreshStatus in const [
        AppConstants.statusContacted,
        AppConstants.statusInterested,
        AppConstants.statusFollowUp,
        AppConstants.statusClosed,
        AppConstants.statusLost,
      ]) {
        expect(
          CustomerRepository.shouldStampFirstContactOnActivity(
            liveCustomer: makeCustomer(id: 'c_$nonFreshStatus', status: nonFreshStatus),
            activityType: AppConstants.activityCall,
          ),
          isFalse,
        );
      }
    });
  });

  group('TeamAnalyticsService pure calculations (Feature 5)', () {
    test('returns safe nulls and zero counts for empty dataset (no NaN/div-by-zero)',
        () {
      final summary = TeamAnalyticsService.compute(
        customers: const [],
        filter: const TeamAnalyticsFilter(),
        usersById: usersById,
        now: now,
      );

      expect(summary.isEmpty, isTrue);
      expect(summary.totalCustomers, 0);
      expect(summary.conversionRate, isNull);
      expect(summary.avgFirstResponseDuration, isNull);
      expect(summary.closedQuotedPriceTotal, 0);
      expect(summary.firstResponseSampleCount, 0);
      expect(summary.leadSourceStats, isEmpty);
      expect(summary.lostReasonStats, isEmpty);
      expect(summary.salesStats, isEmpty);
    });

    test('computes legacy unspecified buckets, exact/missing timestamp counts, and skewed response guard',
        () {
      final base = DateTime(2026, 6, 10, 10, 0);
      final customers = [
        // Closed with exact timestamps & facebook source (2h response)
        makeCustomer(
          id: 'c1',
          salesId: 'sales_1',
          status: AppConstants.statusClosed,
          price: 2000000,
          leadSource: AppConstants.leadSourceFacebook,
          createdAt: base,
          firstContactedAt: base.add(const Duration(hours: 2)),
          closedAt: base.add(const Duration(days: 2)),
        ),
        // Legacy closed missing leadSource, firstContactedAt, closedAt
        makeCustomer(
          id: 'c2',
          salesId: 'sales_2',
          status: AppConstants.statusClosed,
          price: 1500000,
          leadSource: null,
          createdAt: base.subtract(const Duration(days: 1)),
        ),
        // Lost with exact lostAt, missing lostReason -> 'غير محدد', skewed firstContactedAt < createdAt
        makeCustomer(
          id: 'c3',
          salesId: 'sales_1',
          status: AppConstants.statusLost,
          price: 900000,
          leadSource: AppConstants.leadSourceFacebook,
          lostReason: null,
          createdAt: base,
          firstContactedAt: base.subtract(const Duration(minutes: 15)),
          lostAt: base.add(const Duration(days: 1)),
        ),
        // Legacy lost missing lostAt, with price_too_high (4h response)
        makeCustomer(
          id: 'c4',
          salesId: 'admin_1',
          status: AppConstants.statusLost,
          price: 800000,
          leadSource: AppConstants.leadSourceWhatsapp,
          lostReason: AppConstants.lostReasonPriceTooHigh,
          createdAt: base,
          firstContactedAt: base.add(const Duration(hours: 4)),
        ),
        // Active archived lead (excluded by default)
        makeCustomer(
          id: 'c5_arch',
          salesId: 'sales_1',
          status: AppConstants.statusClosed,
          price: 5000000,
          leadSource: AppConstants.leadSourceAqarmap,
          isArchived: true,
          createdAt: base,
        ),
      ];

      // Default: includeArchived = false
      final activeOnly = TeamAnalyticsService.compute(
        customers: customers,
        filter: const TeamAnalyticsFilter(),
        usersById: usersById,
        now: now,
      );

      expect(activeOnly.totalCustomers, 4);
      expect(activeOnly.activeCustomers, 4);
      expect(activeOnly.archivedIncludedCount, 0);
      expect(activeOnly.closedDeals, 2);
      expect(activeOnly.lostCustomers, 2);
      expect(activeOnly.inProgressCustomers, 0);
      expect(activeOnly.conversionRate, closeTo(0.5, 1e-9));
      // Quoted price sum of closed deals only (2M + 1.5M = 3.5M)
      expect(activeOnly.closedQuotedPriceTotal, 3500000);
      // Valid first response samples: c1 (2h) and c4 (4h) => avg 3h
      // c2 missing (legacy), c3 skewed (< createdAt, excluded invalid)
      expect(activeOnly.firstResponseSampleCount, 2);
      expect(activeOnly.firstResponseExcludedLegacyCount, 1);
      expect(activeOnly.firstResponseExcludedInvalidCount, 1);
      expect(activeOnly.avgFirstResponseDuration, const Duration(hours: 3));
      // Exact vs missing closedAt/lostAt counts
      expect(activeOnly.closedWithExactTimestampCount, 1);
      expect(activeOnly.closedMissingTimestampCount, 1);
      expect(activeOnly.lostWithExactTimestampCount, 1);
      expect(activeOnly.lostMissingTimestampCount, 1);

      // Lead source buckets include explicit 'unspecified' / 'غير محدد'
      final unspecifiedSource = activeOnly.leadSourceStats
          .firstWhere((e) => e.key == LeadSourceMetric.unspecifiedKey);
      expect(unspecifiedSource.label, LeadSourceMetric.unspecifiedLabel);
      expect(unspecifiedSource.total, 1);
      expect(unspecifiedSource.closed, 1);
      expect(unspecifiedSource.conversionRate, 1.0);

      final fbSource = activeOnly.leadSourceStats
          .firstWhere((e) => e.key == AppConstants.leadSourceFacebook);
      expect(fbSource.total, 2);
      expect(fbSource.closed, 1);
      expect(fbSource.lost, 1);
      expect(fbSource.conversionRate, closeTo(0.5, 1e-9));

      // Lost reason buckets include explicit 'unspecified' / 'غير محدد'
      final unspecifiedReason = activeOnly.lostReasonStats
          .firstWhere((e) => e.key == LostReasonMetric.unspecifiedKey);
      expect(unspecifiedReason.label, LostReasonMetric.unspecifiedLabel);
      expect(unspecifiedReason.count, 1);
      expect(unspecifiedReason.shareOfLost, closeTo(0.5, 1e-9));

      // Inactive rep marked isActive == false; current salesId credited
      final inactiveRepMetric =
          activeOnly.salesStats.firstWhere((s) => s.salesId == 'sales_2');
      expect(inactiveRepMetric.displayName, 'منى حسن');
      expect(inactiveRepMetric.isActive, isFalse);
      expect(inactiveRepMetric.closed, 1);
      expect(inactiveRepMetric.closedQuotedPriceTotal, 1500000);

      // Unknown UID falls back to Arabic msgUnknownEmployee (never raw UID)
      final withUnknown = TeamAnalyticsService.compute(
        customers: [makeCustomer(id: 'cu', salesId: 'deleted_uid_999')],
        filter: const TeamAnalyticsFilter(),
        usersById: usersById,
        now: now,
      );
      expect(
        withUnknown.salesStats.single.displayName,
        AppConstants.msgUnknownEmployee,
      );

      // includeArchived = true includes c5_arch
      final withArchived = TeamAnalyticsService.compute(
        customers: customers,
        filter: const TeamAnalyticsFilter(includeArchived: true),
        usersById: usersById,
        now: now,
      );
      expect(withArchived.totalCustomers, 5);
      expect(withArchived.archivedIncludedCount, 1);
      expect(withArchived.closedDeals, 3);
      expect(withArchived.closedQuotedPriceTotal, 8500000);
    });

    test('supports all date ranges (last7Days, last30Days, last90Days, custom) and salesperson filter',
        () {
      final customers = [
        makeCustomer(
          id: 'd_2',
          salesId: 'sales_1',
          createdAt: now.subtract(const Duration(days: 2)),
        ),
        makeCustomer(
          id: 'd_15',
          salesId: 'sales_1',
          createdAt: now.subtract(const Duration(days: 15)),
        ),
        makeCustomer(
          id: 'd_60',
          salesId: 'sales_2',
          createdAt: now.subtract(const Duration(days: 60)),
        ),
        makeCustomer(
          id: 'd_120',
          salesId: 'sales_1',
          createdAt: now.subtract(const Duration(days: 120)),
        ),
      ];

      expect(
        TeamAnalyticsService.compute(
          customers: customers,
          filter: const TeamAnalyticsFilter(dateRange: AnalyticsDateRange.all),
          usersById: usersById,
          now: now,
        ).totalCustomers,
        4,
      );
      expect(
        TeamAnalyticsService.compute(
          customers: customers,
          filter:
              const TeamAnalyticsFilter(dateRange: AnalyticsDateRange.last7Days),
          usersById: usersById,
          now: now,
        ).totalCustomers,
        1,
      );
      expect(
        TeamAnalyticsService.compute(
          customers: customers,
          filter: const TeamAnalyticsFilter(
              dateRange: AnalyticsDateRange.last30Days),
          usersById: usersById,
          now: now,
        ).totalCustomers,
        2,
      );
      expect(
        TeamAnalyticsService.compute(
          customers: customers,
          filter: const TeamAnalyticsFilter(
              dateRange: AnalyticsDateRange.last90Days),
          usersById: usersById,
          now: now,
        ).totalCustomers,
        3,
      );
      expect(
        TeamAnalyticsService.compute(
          customers: customers,
          filter: TeamAnalyticsFilter(
            dateRange: AnalyticsDateRange.custom,
            customRange: DateTimeRange(
              start: now.subtract(const Duration(days: 65)),
              end: now.subtract(const Duration(days: 10)),
            ),
          ),
          usersById: usersById,
          now: now,
        ).totalCustomers,
        2,
      );
      // Reassigned lead counts under current salesId when filtered by rep
      expect(
        TeamAnalyticsService.compute(
          customers: customers,
          filter: const TeamAnalyticsFilter(salesId: 'sales_2'),
          usersById: usersById,
          now: now,
        ).totalCustomers,
        1,
      );
    });
  });

  group('TeamAnalyticsScreen & Dashboard integration (Feature 5)', () {
    Widget wrapScreen(Widget child) {
      return MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
      );
    }

    testWidgets('renders empty state cleanly without misleading 0% conversion',
        (tester) async {
      _setViewport(tester, const Size(1280, 900));
      await tester.pumpWidget(
        wrapScreen(
          TeamAnalyticsScreen(
            customers: const [],
            salesUsers: analyticsUsers,
            referenceNow: now,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تحليلات أداء الفريق (الأداء التشغيلي)'), findsOneWidget);
      expect(
        find.textContaining('لا تتوفر بيانات الإيرادات الفعلية أو تكاليف الإعلانات'),
        findsOneWidget,
      );
      expect(find.text('لا توجد بيانات مطابقة للتصفية الحالية'), findsOneWidget);
      expect(find.text('طريقة حساب المؤشرات وحدود البيانات'), findsOneWidget);
      expect(find.byType(BarChart), findsNothing);
      expect(find.byType(PieChart), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders fl_chart charts, no-ROI disclaimer, forward-only notice, and methodology tile with zero overflow at 375x812 and 1280x900',
        (tester) async {
      final legacyOnlyCustomers = [
        makeCustomer(
          id: 'c_a',
          salesId: 'sales_1',
          status: AppConstants.statusClosed,
          price: 2500000,
          leadSource: AppConstants.leadSourceFacebook,
          createdAt: now.subtract(const Duration(days: 3)),
        ),
        makeCustomer(
          id: 'c_b',
          salesId: 'sales_2',
          status: AppConstants.statusLost,
          price: 1200000,
          leadSource: null,
          lostReason: null,
          createdAt: now.subtract(const Duration(days: 4)),
        ),
      ];

      for (final size in [const Size(375, 812), const Size(1280, 900)]) {
        _setViewport(tester, size);
        await tester.pumpWidget(
          wrapScreen(
            TeamAnalyticsScreen(
              key: UniqueKey(),
              customers: legacyOnlyCustomers,
              salesUsers: analyticsUsers,
              referenceNow: now,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('تحليلات أداء الفريق (الأداء التشغيلي)'), findsOneWidget);
        expect(
          find.textContaining('إجمالي الأسعار المعروضة للصفقات المغلقة — ليس إيراداً فعلياً ولا ROI مالياً'),
          findsOneWidget,
        );
        expect(find.text('غير متاح بعد'), findsWidgets);
        expect(find.text('تاريخي متاح'), findsWidgets);
        expect(find.text('يتطلب التتبع الجديد'), findsWidgets);
        expect(find.text('غير محدد'), findsWidgets);
        expect(find.byType(BarChart), findsNWidgets(2));
        expect(find.byType(PieChart), findsOneWidget);
        expect(find.textContaining('(معطل)'), findsWidgets);
        expect(tester.takeException(), isNull);
      }

      // Expand methodology documentation tile
      await tester.ensureVisible(find.text('طريقة حساب المؤشرات وحدود البيانات'));
      await tester.tap(find.text('طريقة حساب المؤشرات وحدود البيانات'));
      await tester.pumpAndSettle();
      expect(find.textContaining('salesId الحالي'), findsWidgets);
      expect(find.textContaining('firstContactedAt'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AdminDashboard shows التحليلات tab for active admin; SalesDashboard has zero analytics access',
        (tester) async {
      final customers = [
        makeCustomer(
          id: 'c_adm_1',
          salesId: 'sales_1',
          status: AppConstants.statusClosed,
          price: 3000000,
          leadSource: AppConstants.leadSourceWhatsapp,
          createdAt: now.subtract(const Duration(days: 1)),
        ),
      ];

      _setViewport(tester, const Size(1280, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminCustomersProvider.overrideWith((ref) => Stream.value(customers)),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1, salesInactive])),
            projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
            rawNotificationsProvider.overrideWith((ref) => Stream.value(const <AppNotification>[])),
          ],
          child: const MaterialApp(
            locale: Locale('ar'),
            supportedLocales: [Locale('ar'), Locale('en')],
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: AdminDashboard(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('التحليلات'), findsOneWidget);
      await tester.tap(find.text('التحليلات'));
      await tester.pumpAndSettle();
      expect(find.text('تحليلات أداء الفريق (الأداء التشغيلي)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // SalesDashboard must NOT have any analytics tab or heading
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            salesCustomersProvider.overrideWith((ref) => Stream.value(customers)),
            rawNotificationsProvider.overrideWith((ref) => Stream.value(const <AppNotification>[])),
          ],
          child: const MaterialApp(home: SalesDashboard()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('التحليلات'), findsNothing);
      expect(find.text('تحليلات أداء الفريق (الأداء التشغيلي)'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
