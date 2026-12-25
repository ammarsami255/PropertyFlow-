import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/features/auth/data/auth_repository.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';
import 'package:propertflow/features/customers/presentation/add_customer_dialog.dart';
import 'package:propertflow/features/properties/data/property_repository.dart';
import 'package:propertflow/features/properties/data/shared_property_repository.dart';
import 'package:propertflow/features/properties/domain/property_models.dart';
import 'package:propertflow/features/properties/domain/shared_unit_model.dart';

class _FakeCustomerRepo extends Fake implements CustomerRepository {
  Map<String, dynamic>? lastAdded;
  Customer? lastUpdated;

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
    lastAdded = {
      'name': name,
      'projectId': projectId,
      'projectName': projectName,
      'unitId': unitId,
      'unitName': unitName,
      'price': price,
    };
    return 'new_cust_1';
  }

  @override
  Future<void> updateCustomerFull({
    required Customer original,
    required Customer updated,
    required String actorId,
    required String actorName,
  }) async {
    lastUpdated = updated;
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
  final now = DateTime(2026, 12, 25, 10, 0);
  final salesUser = AppUser(
    uid: 'sales_1',
    name: 'سيلز اختبار',
    email: 'sales@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: now,
  );

  final sampleSharedUnit = SharedUnitModel(
    id: 'shared_u1',
    companyId: 'shared_comp',
    normalizedCompanyName: 'dev a',
    developerName: 'مطور أ',
    sourceProjectId: 'proj_1',
    sourceUnitId: 'unit_1',
    projectName: 'كمبوند أ',
    unitNumber: 'A101',
    unitType: 'شقة',
    area: 150,
    price: 3000000,
    unitDetails: 'تفاصيل',
    unitStatus: 'available',
    createdAt: now,
    updatedAt: now,
  );

  Widget wrapDialog({
    required _FakeCustomerRepo repo,
    Customer? initialCustomer,
  }) {
    return ProviderScope(
      overrides: [
        customerRepositoryProvider.overrideWithValue(repo),
        currentUserProfileProvider.overrideWith((ref) => Stream.value(salesUser)),
        projectsProvider.overrideWith((ref) => Stream.value(const <Project>[])),
        sharedUnitsStreamProvider
            .overrideWith((ref) => Stream.value(<SharedUnitModel>[sampleSharedUnit])),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showDialog(
                context: context,
                builder: (_) => AddCustomerDialog(initialCustomer: initialCustomer),
              ),
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Switches between DB dropdowns and manual entry on mobile without overflow', (tester) async {
    _setViewport(tester, const Size(375, 812));
    final repo = _FakeCustomerRepo();
    await tester.pumpWidget(wrapDialog(repo: repo));
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    expect(find.text('من قاعدة البيانات'), findsOneWidget);
    expect(find.text('إدخال يدوي'), findsOneWidget);
    expect(find.text('المطور العقاري (اختياري)'), findsOneWidget);

    await tester.ensureVisible(find.text('إدخال يدوي'));
    await tester.tap(find.text('إدخال يدوي'));
    await tester.pumpAndSettle();

    expect(find.text('المطور العقاري (يدوي - اختياري)'), findsOneWidget);
    expect(find.text('المشروع (يدوي - اختياري)'), findsOneWidget);
    expect(find.text('الوحدة (يدوي - اختياري)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Manual developer + project + unit saves null IDs and formatted unitName', (tester) async {
    _setViewport(tester, const Size(1280, 900));
    final repo = _FakeCustomerRepo();
    await tester.pumpWidget(wrapDialog(repo: repo));
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'اسم العميل *'),
      'محمد علي',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم الهاتف (محمول مصري) *'),
      '01012345678',
    );

    await tester.ensureVisible(find.text('إدخال يدوي'));
    await tester.tap(find.text('إدخال يدوي'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'المطور العقاري (يدوي - اختياري)'),
      'إعمار مصر',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'المشروع (يدوي - اختياري)'),
      'ميفيدا',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'الوحدة (يدوي - اختياري)'),
      'شقة 102',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'السعر المعروض (${AppConstants.currency}) *'),
      '5500000',
    );

    await tester.ensureVisible(find.text('حفظ العميل'));
    await tester.tap(find.text('حفظ العميل'));
    await tester.pumpAndSettle();

    expect(repo.lastAdded, isNotNull);
    expect(repo.lastAdded!['projectId'], isNull);
    expect(repo.lastAdded!['unitId'], isNull);
    expect(repo.lastAdded!['projectName'], 'ميفيدا');
    expect(repo.lastAdded!['unitName'], 'إعمار مصر - شقة 102');
    expect(repo.lastAdded!['price'], 5500000.0);
  });

  testWidgets('Manual developer-only saves developer name into unitName', (tester) async {
    _setViewport(tester, const Size(1280, 900));
    final repo = _FakeCustomerRepo();
    await tester.pumpWidget(wrapDialog(repo: repo));
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'اسم العميل *'), 'سارة');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم الهاتف (محمول مصري) *'),
      '01112345678',
    );
    await tester.ensureVisible(find.text('إدخال يدوي'));
    await tester.tap(find.text('إدخال يدوي'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'المطور العقاري (يدوي - اختياري)'),
      'بالم هيلز',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'السعر المعروض (${AppConstants.currency}) *'),
      '4000000',
    );

    await tester.ensureVisible(find.text('حفظ العميل'));
    await tester.tap(find.text('حفظ العميل'));
    await tester.pumpAndSettle();

    expect(repo.lastAdded!['projectId'], isNull);
    expect(repo.lastAdded!['unitId'], isNull);
    expect(repo.lastAdded!['projectName'], isNull);
    expect(repo.lastAdded!['unitName'], 'بالم هيلز');
  });

  testWidgets('Rejects combined manual developer + unit over 200 chars', (tester) async {
    _setViewport(tester, const Size(1280, 900));
    final repo = _FakeCustomerRepo();
    await tester.pumpWidget(wrapDialog(repo: repo));
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'اسم العميل *'), 'أحمد');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم الهاتف (محمول مصري) *'),
      '01212345678',
    );
    await tester.ensureVisible(find.text('إدخال يدوي'));
    await tester.tap(find.text('إدخال يدوي'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'المطور العقاري (يدوي - اختياري)'),
      'ا' * 80,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'الوحدة (يدوي - اختياري)'),
      'و' * 150,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'السعر المعروض (${AppConstants.currency}) *'),
      '1000000',
    );

    await tester.ensureVisible(find.text('حفظ العميل'));
    await tester.tap(find.text('حفظ العميل'));
    await tester.pumpAndSettle();

    expect(repo.lastAdded, isNull);
    expect(find.text(AppConstants.msgTextTooLong), findsWidgets);
  });

  testWidgets('Edit mode auto-opens in manual mode for customers without DB IDs', (tester) async {
    _setViewport(tester, const Size(1280, 900));
    final repo = _FakeCustomerRepo();
    final manualCustomer = Customer(
      id: 'c_manual',
      companyId: 'comp_1',
      name: 'عميل يدوي',
      phone: '01512345678',
      phoneNormalized: '201512345678',
      salesId: 'sales_1',
      status: AppConstants.statusFresh,
      projectName: 'مشروع خارجي',
      unitName: 'مطور خارجي - فيلا 7',
      price: 8000000,
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(wrapDialog(repo: repo, initialCustomer: manualCustomer));
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    expect(find.text('المشروع (يدوي - اختياري)'), findsOneWidget);
    expect(find.text('مشروع خارجي'), findsOneWidget);
    expect(find.text('مطور خارجي - فيلا 7'), findsOneWidget);

    await tester.ensureVisible(find.text('حفظ التعديلات'));
    await tester.tap(find.text('حفظ التعديلات'));
    await tester.pumpAndSettle();

    expect(repo.lastUpdated, isNotNull);
    expect(repo.lastUpdated!.projectId, isNull);
    expect(repo.lastUpdated!.unitId, isNull);
    expect(repo.lastUpdated!.projectName, 'مشروع خارجي');
    expect(repo.lastUpdated!.unitName, 'مطور خارجي - فيلا 7');
  });
}
