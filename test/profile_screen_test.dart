import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/features/auth/data/auth_repository.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/company/domain/company_model.dart';
import 'package:propertflow/features/profile/presentation/profile_screen.dart';

class _FakeAuthRepository implements AuthRepository {
  String? lastUpdatedUid;
  String? lastUpdatedName;
  String? lastResetEmail;
  bool signedOut = false;

  @override
  Stream<User?> get authStateChanges => const Stream.empty();

  @override
  User? get currentFirebaseUser => null;

  @override
  Future<void> updateUserName({
    required String uid,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FormatException(AppConstants.msgRequiredField);
    }
    lastUpdatedUid = uid;
    lastUpdatedName = trimmed;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    lastResetEmail = email.trim();
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
  }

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
  Future<void> toggleSalesActiveStatus({
    required String salesUid,
    required bool isActive,
  }) =>
      throw UnimplementedError();

  @override
  Stream<List<AppUser>> watchSalesEmployees(String companyId) =>
      const Stream.empty();
}

void main() {
  final sampleAdmin = AppUser(
    uid: 'user_123',
    name: 'أحمد محمد',
    email: 'ahmed@princesshorse.com',
    companyId: 'comp_abc',
    role: AppConstants.roleAdmin,
    isActive: true,
    createdAt: DateTime(2026, 9, 14),
  );

  final sampleCompany = Company(
    id: 'comp_abc',
    name: 'Princess Horse',
    createdAt: DateTime(2026, 9, 14),
    isActive: true,
  );

  Widget buildTestApp({
    required _FakeAuthRepository fakeRepo,
    required AppUser? user,
    Company? company,
  }) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(fakeRepo),
        currentUserProfileProvider.overrideWith((ref) => Stream.value(user)),
        currentCompanyProvider.overrideWith((ref) async => company),
      ],
      child: const MaterialApp(
        home: ProfileScreen(),
      ),
    );
  }

  group('ProfileScreen (حسابي) Tests', () {
    testWidgets('Displays Arabic title, user details, role, and company info', (tester) async {
      final fakeRepo = _FakeAuthRepository();
      await tester.pumpWidget(
        buildTestApp(
          fakeRepo: fakeRepo,
          user: sampleAdmin,
          company: sampleCompany,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('حسابي'), findsOneWidget);
      expect(find.text('أحمد محمد'), findsNWidgets(2)); // Header + info row
      expect(find.text('ahmed@princesshorse.com'), findsNWidgets(2)); // Header + info row
      expect(find.text('مسؤول النظام'), findsNWidgets(2)); // Badge + info row
      expect(find.text('حساب نشط'), findsOneWidget);
      expect(find.text('Princess Horse'), findsOneWidget);
      expect(find.text('comp_abc'), findsOneWidget);
      expect(find.text('2026/09/14'), findsOneWidget);
    });

    testWidgets('Displays Sales role and handles missing company gracefully', (tester) async {
      final fakeRepo = _FakeAuthRepository();
      final salesUser = sampleAdmin.copyWith(role: AppConstants.roleSales);

      await tester.pumpWidget(
        buildTestApp(
          fakeRepo: fakeRepo,
          user: salesUser,
          company: null,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('مسؤول مبيعات'), findsNWidgets(2));
      expect(find.text('غير متوفر'), findsOneWidget);
    });

    testWidgets('Validates empty name and saves updated display name', (tester) async {
      final fakeRepo = _FakeAuthRepository();
      await tester.pumpWidget(
        buildTestApp(
          fakeRepo: fakeRepo,
          user: sampleAdmin,
          company: sampleCompany,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('تعديل الاسم'));
      await tester.pumpAndSettle();

      // Empty name validation
      await tester.enterText(find.byType(TextFormField), '   ');
      await tester.tap(find.text('حفظ التغييرات'));
      await tester.pumpAndSettle();
      expect(find.text(AppConstants.msgRequiredField), findsOneWidget);
      expect(fakeRepo.lastUpdatedName, isNull);

      // Valid updated name
      await tester.enterText(find.byType(TextFormField), '  أحمد سامي  ');
      await tester.tap(find.text('حفظ التغييرات'));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastUpdatedUid, 'user_123');
      expect(fakeRepo.lastUpdatedName, 'أحمد سامي');
      expect(find.text('تم تحديث الاسم بنجاح'), findsOneWidget);
    });

    testWidgets('Sends password reset email after confirmation', (tester) async {
      final fakeRepo = _FakeAuthRepository();
      await tester.pumpWidget(
        buildTestApp(
          fakeRepo: fakeRepo,
          user: sampleAdmin,
          company: sampleCompany,
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('إعادة تعيين كلمة المرور'));
      await tester.tap(find.text('إعادة تعيين كلمة المرور'));
      await tester.pumpAndSettle();

      expect(find.text('إرسال الرابط'), findsOneWidget);
      await tester.tap(find.text('إرسال الرابط'));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastResetEmail, 'ahmed@princesshorse.com');
      expect(
        find.text('تم إرسال رابط إعادة تعيين كلمة المرور إلى بريدك الإلكتروني'),
        findsOneWidget,
      );
    });

    testWidgets('Handles null profile cleanly', (tester) async {
      final fakeRepo = _FakeAuthRepository();
      await tester.pumpWidget(
        buildTestApp(
          fakeRepo: fakeRepo,
          user: null,
          company: null,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('لا توجد بيانات حساب متاحة حالياً'), findsOneWidget);
    });

    testWidgets('Renders cleanly on mobile viewport without overflow', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeRepo = _FakeAuthRepository();
      await tester.pumpWidget(
        buildTestApp(
          fakeRepo: fakeRepo,
          user: sampleAdmin,
          company: sampleCompany,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('حسابي'), findsOneWidget);
    });
  });
}
