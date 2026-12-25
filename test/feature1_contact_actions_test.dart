import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/core/utils/phone_utils.dart';
import 'package:propertflow/features/auth/data/auth_repository.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';
import 'package:propertflow/features/customers/domain/customer_activity_model.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';
import 'package:propertflow/features/customers/presentation/customer_details_screen.dart';
import 'package:propertflow/features/customers/presentation/widgets/customer_contact_actions.dart';
import 'package:propertflow/features/dashboard/presentation/admin_dashboard.dart';
import 'package:propertflow/features/dashboard/presentation/fresh_leads_screen.dart';
import 'package:propertflow/features/dashboard/presentation/sales_dashboard.dart';
import 'package:propertflow/features/notifications/data/notification_repository.dart';
import 'package:propertflow/features/notifications/domain/app_notification_model.dart';
import 'package:propertflow/features/properties/data/property_repository.dart';
import 'package:propertflow/features/properties/domain/property_models.dart';

class _LoggedActivity {
  final String customerId;
  final String type;
  final String summary;
  final String actorId;
  final String actorName;

  const _LoggedActivity({
    required this.customerId,
    required this.type,
    required this.summary,
    required this.actorId,
    required this.actorName,
  });
}

class _FakeCustomerRepository extends Fake implements CustomerRepository {
  final List<_LoggedActivity> loggedActivities = [];
  Completer<void>? pendingSubmitCompleter;

  @override
  Future<void> addManualActivity({
    required Customer customer,
    required String type,
    required String summary,
    required String actorId,
    required String actorName,
  }) async {
    loggedActivities.add(
      _LoggedActivity(
        customerId: customer.id,
        type: type,
        summary: summary,
        actorId: actorId,
        actorName: actorName,
      ),
    );
    if (pendingSubmitCompleter != null) {
      await pendingSubmitCompleter!.future;
    }
  }

  @override
  Stream<Customer?> watchCustomerById(String customerId) =>
      Stream.value(null);

  @override
  Stream<List<CustomerActivity>> watchActivities({
    required String customerId,
    required String companyId,
  }) =>
      Stream.value(const []);

  @override
  Future<String?> resolveSalesName(String salesId) async => 'أحمد علي';
}

AppUser _makeUser({
  String uid = 'sales_1',
  String role = AppConstants.roleSales,
  bool isActive = true,
}) {
  return AppUser(
    uid: uid,
    name: role == AppConstants.roleAdmin ? 'مدير النظام' : 'أحمد المبيعات',
    email: role == AppConstants.roleAdmin ? 'admin@pf.test' : 'sales@pf.test',
    companyId: 'comp_1',
    role: role,
    isActive: isActive,
    createdAt: DateTime(2026, 1, 1),
  );
}

Customer _makeCustomer({
  String id = 'cust_1',
  String name = 'محمد حسن',
  String phone = '01012345678',
  String phoneNormalized = '201012345678',
  String salesId = 'sales_1',
  String? projectName = 'بالم هيلز',
  String? unitName = 'A-101',
}) {
  return Customer(
    id: id,
    companyId: 'comp_1',
    name: name,
    phone: phone,
    phoneNormalized: phoneNormalized,
    salesId: salesId,
    status: AppConstants.statusFresh,
    projectName: projectName,
    unitName: unitName,
    price: 2500000,
    createdAt: DateTime(2026, 1, 10),
    updatedAt: DateTime(2026, 1, 10),
  );
}

Widget _wrapContactActions({
  required Customer customer,
  required _FakeCustomerRepository repo,
  AppUser? user,
  bool compact = false,
  bool canLogActivity = true,
  Future<bool> Function(Uri uri)? onLaunchUri,
  Future<void> Function(String text)? onCopyText,
}) {
  final effectiveUser = user ?? _makeUser();
  return ProviderScope(
    overrides: [
      customerRepositoryProvider.overrideWithValue(repo),
      currentUserProfileProvider
          .overrideWith((ref) => Stream.value(effectiveUser)),
    ],
    child: MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: CustomerContactActions(
              customer: customer,
              compact: compact,
              canLogActivity: canLogActivity,
              onLaunchUri: onLaunchUri,
              onCopyText: onCopyText,
            ),
          ),
        ),
      ),
    ),
  );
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
  group('PhoneUtils Feature 1 helpers', () {
    test('normalizeDigits converts Arabic-Indic and Extended Arabic-Indic digits', () {
      expect(PhoneUtils.normalizeDigits('٠١٠١٢٣٤٥٦٧٨'), '01012345678');
      expect(PhoneUtils.normalizeDigits('۰۱۲۹۸۷۶۵۴۳۲'), '01298765432');
      expect(PhoneUtils.normalizeDigits('+٢٠ ١٠-١٢٣٤-٥٦٧٨'), '+20 10-1234-5678');
      expect(PhoneUtils.normalizeDigits('01599999999'), '01599999999');
    });

    test('normalizeEgyptianPhone supports Arabic-Indic and all Egyptian formats', () {
      expect(PhoneUtils.normalizeEgyptianPhone('٠١٠١٢٣٤٥٦٧٨'), '201012345678');
      expect(PhoneUtils.normalizeEgyptianPhone('+٢٠١١١٢٣٤٥٦٧٨'), '201112345678');
      expect(PhoneUtils.normalizeEgyptianPhone('٠٠٢٠١٢١٢٣٤٥٦٧٨'), '201212345678');
      expect(PhoneUtils.normalizeEgyptianPhone('۰۱۵۱۲۳۴۵۶۷۸'), '201512345678');
      expect(PhoneUtils.normalizeEgyptianPhone('010-1234-5678'), '201012345678');
      expect(PhoneUtils.normalizeEgyptianPhone('+20 10 1234 5678'), '201012345678');
      expect(PhoneUtils.normalizeEgyptianPhone('00201012345678'), '201012345678');
      expect(PhoneUtils.normalizeEgyptianPhone('201012345678'), '201012345678');
      expect(PhoneUtils.normalizeEgyptianPhone('01312345678'), isNull);
      expect(PhoneUtils.normalizeEgyptianPhone(''), isNull);
      expect(PhoneUtils.normalizeEgyptianPhone(null), isNull);
    });

    test('toLocalDisplay returns local format for valid or trimmed raw otherwise', () {
      expect(PhoneUtils.toLocalDisplay('+201012345678'), '01012345678');
      expect(PhoneUtils.toLocalDisplay('00201112345678'), '01112345678');
      expect(PhoneUtils.toLocalDisplay('٠١٢١٢٣٤٥٦٧٨'), '01212345678');
      expect(PhoneUtils.toLocalDisplay('201512345678'), '01512345678');
      expect(PhoneUtils.toLocalDisplay('  12345  '), '12345');
      expect(PhoneUtils.toLocalDisplay('   '), '');
      expect(PhoneUtils.toLocalDisplay(null), '');
    });

    test('toE164 and buildTelUri format valid numbers and reject invalid ones', () {
      expect(PhoneUtils.toE164('01012345678'), '+201012345678');
      expect(PhoneUtils.toE164('٠١١١٢٣٤٥٦٧٨'), '+201112345678');
      expect(PhoneUtils.toE164('0223456789'), isNull);
      expect(PhoneUtils.toE164(''), isNull);

      final telUri = PhoneUtils.buildTelUri('010-1234-5678');
      expect(telUri, isNotNull);
      expect(telUri!.scheme, 'tel');
      expect(telUri.path, '+201012345678');
      expect(telUri.toString(), 'tel:+201012345678');

      expect(PhoneUtils.buildTelUri('invalid'), isNull);
      expect(PhoneUtils.buildTelUri(null), isNull);
    });

    test('buildWhatsAppMessage includes only non-empty real values', () {
      final full = PhoneUtils.buildWhatsAppMessage(
        customerName: 'سارة أحمد',
        projectName: 'ماونتن فيو',
        unitName: 'B-202',
      );
      expect(full, contains('سارة أحمد'));
      expect(full, contains('ماونتن فيو'));
      expect(full, contains('B-202'));

      final projectOnly = PhoneUtils.buildWhatsAppMessage(
        customerName: 'سارة أحمد',
        projectName: 'ماونتن فيو',
        unitName: '   ',
      );
      expect(projectOnly, contains('سارة أحمد'));
      expect(projectOnly, contains('ماونتن فيو'));
      expect(projectOnly, isNot(contains('الوحدة')));

      final nameOnly = PhoneUtils.buildWhatsAppMessage(
        customerName: 'سارة أحمد',
      );
      expect(nameOnly, contains('سارة أحمد'));
      expect(nameOnly, isNot(contains('مشروع')));
      expect(nameOnly, isNot(contains('الوحدة')));
    });

    test('buildWhatsAppUri omits plus, encodes Arabic text, rejects invalid phones', () {
      const msg = 'أهلاً بحضرتك أ/ محمد';
      final uri = PhoneUtils.buildWhatsAppUri(
        phone: '+٢٠ ١٠ ١٢٣٤ ٥٦٧٨',
        message: msg,
      );
      expect(uri, isNotNull);
      expect(uri!.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/201012345678');
      expect(uri.toString(), isNot(contains('wa.me/+')));
      expect(uri.toString(), contains('%'));
      expect(uri.queryParameters['text'], msg);

      expect(
        PhoneUtils.buildWhatsAppUri(phone: '12345', message: msg),
        isNull,
      );
      expect(
        PhoneUtils.buildWhatsAppUri(phone: '', message: msg),
        isNull,
      );
    });

    test('buildWhatsAppUri encodes newlines, emoji, & and # safely', () {
      const msg = 'أهلاً 👋\nمشروع A & B #102';
      final uri = PhoneUtils.buildWhatsAppUri(
        phone: '01012345678',
        message: msg,
      );
      expect(uri, isNotNull);
      expect(uri!.path, '/201012345678');
      expect(uri.fragment, isEmpty);
      expect(uri.queryParameters['text'], msg);
      expect(uri.toString(), contains('%0A'));
      expect(uri.toString(), contains('%26'));
      expect(uri.toString(), contains('%23'));
    });
  });

  group('CustomerContactActions widget tests', () {
    testWidgets('Call and WhatsApp launch expected URIs without auto-logging', (tester) async {
      final repo = _FakeCustomerRepository();
      final launchedUris = <Uri>[];
      final customer = _makeCustomer(phone: '٠١٠-١٢٣٤-٥٦٧٨');

      await tester.pumpWidget(
        _wrapContactActions(
          customer: customer,
          repo: repo,
          onLaunchUri: (uri) async {
            launchedUris.add(uri);
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('اتصال'));
      await tester.pumpAndSettle();
      expect(launchedUris.length, 1);
      expect(launchedUris.first.toString(), 'tel:+201012345678');
      expect(repo.loggedActivities, isEmpty);
      expect(find.text('تسجيل النتيجة'), findsOneWidget);

      await tester.tap(find.text('واتساب'));
      await tester.pumpAndSettle();
      expect(launchedUris.length, 2);
      expect(launchedUris.last.scheme, 'https');
      expect(launchedUris.last.host, 'wa.me');
      expect(launchedUris.last.path, '/201012345678');
      expect(launchedUris.last.queryParameters['text'], contains('محمد حسن'));
      expect(launchedUris.last.queryParameters['text'], contains('بالم هيلز'));
      expect(launchedUris.last.queryParameters['text'], contains('A-101'));
      expect(repo.loggedActivities, isEmpty);
    });

    testWidgets('WhatsApp fallback copies phone and message when launch returns false or throws', (tester) async {
      final repo = _FakeCustomerRepository();
      final copied = <String>[];
      final customer = _makeCustomer();

      await tester.pumpWidget(
        _wrapContactActions(
          customer: customer,
          repo: repo,
          onLaunchUri: (_) async => false,
          onCopyText: (text) async => copied.add(text),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('واتساب'));
      await tester.pumpAndSettle();
      expect(copied.length, 1);
      expect(copied.first, contains('01012345678'));
      expect(copied.first, contains('محمد حسن'));
      expect(find.textContaining('تعذر فتح واتساب'), findsOneWidget);
      expect(repo.loggedActivities, isEmpty);

      await tester.pumpWidget(
        _wrapContactActions(
          customer: customer,
          repo: repo,
          onLaunchUri: (_) async => throw Exception('No WhatsApp app'),
          onCopyText: (text) async => copied.add(text),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('واتساب'));
      await tester.pumpAndSettle();
      expect(copied.length, 2);
      expect(copied.last, contains('01012345678'));
      expect(copied.last, contains('بالم هيلز'));
      expect(repo.loggedActivities, isEmpty);
    });

    testWidgets('WhatsApp fallback reports honestly when clipboard copy throws', (tester) async {
      final repo = _FakeCustomerRepository();
      final customer = _makeCustomer();

      await tester.pumpWidget(
        _wrapContactActions(
          customer: customer,
          repo: repo,
          onLaunchUri: (_) async => false,
          onCopyText: (_) async => throw Exception('Clipboard blocked'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('واتساب'));
      await tester.pumpAndSettle();
      expect(find.textContaining('تعذر فتح واتساب أو نسخ الرسالة تلقائياً'), findsOneWidget);
      expect(find.textContaining('تم نسخ الرقم والرسالة إلى الحافظة'), findsNothing);
      expect(repo.loggedActivities, isEmpty);
    });

    testWidgets('Copy phone copies local formatted phone and never logs activity', (tester) async {
      final repo = _FakeCustomerRepository();
      final copied = <String>[];
      final customer = _makeCustomer(phone: '+20 10 1234 5678');

      await tester.pumpWidget(
        _wrapContactActions(
          customer: customer,
          repo: repo,
          onCopyText: (text) async => copied.add(text),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('نسخ الرقم'));
      await tester.pumpAndSettle();

      expect(copied, ['01012345678']);
      expect(find.text('تم نسخ رقم الهاتف'), findsOneWidget);
      expect(repo.loggedActivities, isEmpty);
    });

    testWidgets('Invalid and empty phones disable Call/WhatsApp safely', (tester) async {
      final repo = _FakeCustomerRepository();
      var launchCalled = false;
      final copied = <String>[];

      final invalidCustomer = _makeCustomer(
        phone: '12345',
        phoneNormalized: '',
      );
      await tester.pumpWidget(
        _wrapContactActions(
          customer: invalidCustomer,
          repo: repo,
          compact: true,
          onLaunchUri: (_) async {
            launchCalled = true;
            return true;
          },
          onCopyText: (text) async => copied.add(text),
        ),
      );
      await tester.pumpAndSettle();

      final buttons =
          tester.widgetList<IconButton>(find.byType(IconButton)).toList();
      expect(buttons[0].onPressed, isNull);
      expect(buttons[0].tooltip, 'رقم الهاتف غير صالح');
      expect(buttons[1].onPressed, isNull);
      expect(buttons[1].tooltip, 'رقم الهاتف غير صالح');
      expect(buttons[2].onPressed, isNotNull);
      expect(launchCalled, isFalse);

      await tester.tap(find.byIcon(Icons.copy_outlined));
      await tester.pumpAndSettle();
      expect(copied, ['12345']);
      expect(repo.loggedActivities, isEmpty);

      final emptyCustomer = _makeCustomer(phone: '   ', phoneNormalized: '');
      await tester.pumpWidget(
        _wrapContactActions(
          customer: emptyCustomer,
          repo: repo,
          compact: true,
        ),
      );
      await tester.pumpAndSettle();

      final emptyButtons =
          tester.widgetList<IconButton>(find.byType(IconButton)).toList();
      expect(emptyButtons[0].onPressed, isNull);
      expect(emptyButtons[1].onPressed, isNull);
      expect(emptyButtons[2].onPressed, isNull);
    });

    testWidgets('Confirming call outcome logs call_attempt or call, cancel logs nothing', (tester) async {
      final repo = _FakeCustomerRepository();
      final customer = _makeCustomer();

      await tester.pumpWidget(
        _wrapContactActions(
          customer: customer,
          repo: repo,
          onLaunchUri: (_) async => true,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Cancel logs nothing
      await tester.tap(find.text('اتصال'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل النتيجة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تجاهل'));
      await tester.pumpAndSettle();
      expect(repo.loggedActivities, isEmpty);

      // 2. Default unconfirmed attempt logs call_attempt
      await tester.tap(find.text('اتصال'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل النتيجة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ النتيجة'));
      await tester.pumpAndSettle();
      expect(repo.loggedActivities.length, 1);
      expect(repo.loggedActivities.last.type, AppConstants.activityCallAttempt);

      // 3. Confirmed contact logs call
      await tester.tap(find.text('اتصال'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل النتيجة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تواصل فعلي مؤكد'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ النتيجة'));
      await tester.pumpAndSettle();
      expect(repo.loggedActivities.length, 2);
      expect(repo.loggedActivities.last.type, AppConstants.activityCall);
    });

    testWidgets('Confirming WhatsApp outcome logs whatsapp_attempt and whatsapp', (tester) async {
      final repo = _FakeCustomerRepository();
      final customer = _makeCustomer();

      await tester.pumpWidget(
        _wrapContactActions(
          customer: customer,
          repo: repo,
          onLaunchUri: (_) async => true,
        ),
      );
      await tester.pumpAndSettle();

      // Attempt
      await tester.tap(find.text('واتساب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل النتيجة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ النتيجة'));
      await tester.pumpAndSettle();
      expect(repo.loggedActivities.length, 1);
      expect(
        repo.loggedActivities.last.type,
        AppConstants.activityWhatsappAttempt,
      );

      // Confirmed
      await tester.tap(find.text('واتساب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل النتيجة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تواصل فعلي مؤكد'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ النتيجة'));
      await tester.pumpAndSettle();
      expect(repo.loggedActivities.length, 2);
      expect(repo.loggedActivities.last.type, AppConstants.activityWhatsapp);
    });

    testWidgets('Submitting guard prevents duplicate activity records on double-tap', (tester) async {
      final repo = _FakeCustomerRepository();
      repo.pendingSubmitCompleter = Completer<void>();
      final customer = _makeCustomer();

      await tester.pumpWidget(
        _wrapContactActions(
          customer: customer,
          repo: repo,
          onLaunchUri: (_) async => true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('اتصال'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل النتيجة'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('حفظ النتيجة'));
      await tester.pump();
      // Button is now disabled with a spinner; tapping again must not duplicate.
      await tester.tap(find.byType(ElevatedButton), warnIfMissed: false);
      await tester.pump();

      expect(repo.loggedActivities.length, 1);

      repo.pendingSubmitCompleter!.complete();
      await tester.pumpAndSettle();
      expect(repo.loggedActivities.length, 1);
    });

    testWidgets('Integrated screens render with zero overflow at 375x812 and 1280x900', (tester) async {
      for (final size in const [Size(375, 812), Size(1280, 900)]) {
        _setViewport(tester, size);
        final repo = _FakeCustomerRepository();
        final admin = _makeUser(uid: 'admin_1', role: AppConstants.roleAdmin);
        final sales = _makeUser(uid: 'sales_1', role: AppConstants.roleSales);
        final customer = _makeCustomer();

        // AdminDashboard
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              customerRepositoryProvider.overrideWithValue(repo),
              currentUserProfileProvider
                  .overrideWith((ref) => Stream.value(admin)),
              adminCustomersProvider
                  .overrideWith((ref) => Stream.value([customer])),
              adminSalesListProvider
                  .overrideWith((ref) => Stream.value([sales])),
              projectsProvider
                  .overrideWith((ref) => Stream.value(const <Project>[])),
              rawNotificationsProvider
                  .overrideWith((ref) => Stream.value(const <AppNotification>[])),
            ],
            child: const MaterialApp(home: AdminDashboard()),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // FreshLeadsScreen
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              customerRepositoryProvider.overrideWithValue(repo),
              currentUserProfileProvider
                  .overrideWith((ref) => Stream.value(admin)),
              adminCustomersProvider
                  .overrideWith((ref) => Stream.value([customer])),
              adminSalesListProvider
                  .overrideWith((ref) => Stream.value([sales])),
            ],
            child: const MaterialApp(
              home: Scaffold(body: SingleChildScrollView(child: FreshLeadsScreen())),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // SalesDashboard
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              customerRepositoryProvider.overrideWithValue(repo),
              currentUserProfileProvider
                  .overrideWith((ref) => Stream.value(sales)),
              salesCustomersProvider
                  .overrideWith((ref) => Stream.value([customer])),
              rawNotificationsProvider
                  .overrideWith((ref) => Stream.value(const <AppNotification>[])),
            ],
            child: const MaterialApp(home: SalesDashboard()),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // CustomerDetailsScreen
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              customerRepositoryProvider.overrideWithValue(repo),
              currentUserProfileProvider
                  .overrideWith((ref) => Stream.value(sales)),
              customerByIdProvider(customer.id)
                  .overrideWith((ref) => Stream.value(customer)),
              customerActivitiesProvider(customer.id)
                  .overrideWith((ref) => Stream.value(const [])),
            ],
            child: MaterialApp(home: CustomerDetailsScreen(customer: customer)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });
}
