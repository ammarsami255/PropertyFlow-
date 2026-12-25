import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../company/domain/company_model.dart';
import '../domain/user_model.dart';

class DisabledAccountException implements Exception {
  final String message;
  const DisabledAccountException(this.message);

  @override
  String toString() => message;
}

class AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  AuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentFirebaseUser => _auth.currentUser;

  /// Real-time stream of the current user's profile from Firestore.
  Stream<AppUser?> watchUserProfile(String uid) {
    return _firestore
        .collection(AppConstants.colUsers)
        .doc(uid)
        .snapshots()
        .map((doc) {
      if (!doc.exists) return null;
      return AppUser.fromFirestore(doc);
    });
  }

  /// Sign in with email and password.
  /// Enforces account active status: if disabled, signs out immediately and throws [DisabledAccountException].
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = credential.user;
      if (user == null) {
        throw const FormatException(AppConstants.msgInvalidLogin);
      }

      final doc = await _firestore
          .collection(AppConstants.colUsers)
          .doc(user.uid)
          .get();

      if (!doc.exists) {
        await _auth.signOut();
        throw const FormatException(AppConstants.msgInvalidLogin);
      }

      final appUser = AppUser.fromFirestore(doc);

      if (!appUser.isActive) {
        await _auth.signOut();
        throw const DisabledAccountException(AppConstants.msgAccountDisabled);
      }

      return appUser;
    } on FirebaseAuthException catch (_) {
      throw const FormatException(AppConstants.msgInvalidLogin);
    }
  }

  /// Register a new Company and create its Admin user.
  Future<AppUser> registerCompanyAdmin({
    required String companyName,
    required String adminName,
    required String email,
    required String password,
  }) async {
    final trimmedCompanyName = companyName.trim();
    if (trimmedCompanyName.isEmpty) {
      throw const FormatException(AppConstants.msgRequiredField);
    }
    final normalizedCompanyName = trimmedCompanyName.toLowerCase();
    final companyRegistryRef = _firestore
        .collection(AppConstants.colCompanyRegistry)
        .doc(normalizedCompanyName);

    // 1. Check if company name is already taken
    final existingRegistry = await companyRegistryRef.get();
    if (existingRegistry.exists) {
      throw const FormatException(AppConstants.msgDuplicateCompany);
    }

    User? user;
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      user = cred.user;
      if (user == null) {
        throw const FormatException('تعذر إنشاء الحساب');
      }

      final now = DateTime.now();
      final companyRef = _firestore.collection(AppConstants.colCompanies).doc();

      // 1. Create Admin Profile first so user document exists in Firestore
      final appUser = AppUser(
        uid: user.uid,
        name: adminName.trim(),
        email: email.trim(),
        companyId: companyRef.id,
        role: AppConstants.roleAdmin,
        isActive: true,
        createdAt: now,
      );

      await _firestore
          .collection(AppConstants.colUsers)
          .doc(user.uid)
          .set(appUser.toMap());

      // 2. Register Company Name in Registry
      await companyRegistryRef.set({
        'companyId': companyRef.id,
        'name': trimmedCompanyName,
        'createdAt': Timestamp.fromDate(now),
      });

      // 3. Create Company Document
      await companyRef.set({
        'name': trimmedCompanyName,
        'normalizedName': normalizedCompanyName,
        'createdAt': Timestamp.fromDate(now),
        'isActive': true,
      });

      return appUser;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw const FormatException('البريد الإلكتروني مستخدم بالفعل');
      } else if (e.code == 'weak-password') {
        throw const FormatException('كلمة المرور ضعيفة جداً');
      } else if (e.code == 'configuration-not-found') {
        throw const FormatException('يرجى تفعيل Email/Password في Firebase Console');
      }
      throw FormatException(e.message ?? AppConstants.msgGenericError);
    } catch (e) {
      // Cleanup created auth user if firestore write failed
      if (user != null) {
        try {
          await user.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Sign out the current user.
  Future<void> signOut() async {
    await _auth.signOut();
  }

  /// Updates the user's display name in Firestore and best-effort in Firebase Auth.
  Future<void> updateUserName({
    required String uid,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FormatException(AppConstants.msgRequiredField);
    }

    await _firestore
        .collection(AppConstants.colUsers)
        .doc(uid)
        .update({'name': trimmed});

    final currentUser = _auth.currentUser;
    if (currentUser != null && currentUser.uid == uid) {
      try {
        await currentUser.updateDisplayName(trimmed);
      } catch (_) {}
    }
  }

  /// Sends a password reset email via Firebase Auth.
  Future<void> sendPasswordResetEmail(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      throw const FormatException(AppConstants.msgRequiredField);
    }

    try {
      await _auth.sendPasswordResetEmail(email: trimmed);
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'invalid-email':
          throw const FormatException('يرجى إدخال بريد إلكتروني صحيح');
        case 'user-not-found':
          throw const FormatException('لا يوجد حساب مسجل بهذا البريد الإلكتروني');
        case 'too-many-requests':
          throw const FormatException('تم إرسال عدة طلبات مؤخراً، يرجى المحاولة لاحقاً');
        case 'network-request-failed':
          throw const FormatException('تعذر الاتصال بالشبكة، يرجى التحقق من الإنترنت والمحاولة مرة أخرى');
        default:
          throw const FormatException(AppConstants.msgGenericError);
      }
    }
  }

  /// Fetches company details for the given company ID.
  Future<Company?> fetchCompany(String companyId) async {
    if (companyId.isEmpty) return null;
    final doc = await _firestore
        .collection(AppConstants.colCompanies)
        .doc(companyId)
        .get();
    if (!doc.exists) return null;
    return Company.fromFirestore(doc);
  }

  /// Admin creates a new Sales employee account.
  ///
  /// Uses a temporary secondary [FirebaseApp] to avoid logging out the current Admin!
  Future<String> createSalesEmployee({
    required String adminCompanyId,
    required String name,
    required String email,
    required String password,
  }) async {
    final tempAppName = 'SecondaryAuth_${DateTime.now().microsecondsSinceEpoch}';
    final tempApp = await Firebase.initializeApp(
      name: tempAppName,
      options: Firebase.app().options,
    );

    try {
      final tempAuth = FirebaseAuth.instanceFor(app: tempApp);
      final cred = await tempAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final newUid = cred.user!.uid;
      final now = DateTime.now();

      final newSalesUser = AppUser(
        uid: newUid,
        name: name.trim(),
        email: email.trim(),
        companyId: adminCompanyId,
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: now,
      );

      // Write profile in primary Firestore
      await _firestore
          .collection(AppConstants.colUsers)
          .doc(newUid)
          .set(newSalesUser.toMap());

      return newUid;
    } finally {
      await tempApp.delete();
    }
  }

  /// Toggles a sales employee's active status (Admin only).
  Future<void> toggleSalesActiveStatus({
    required String salesUid,
    required bool isActive,
  }) async {
    final trimmedUid = salesUid.trim();
    if (trimmedUid.isEmpty) {
      throw const FormatException(AppConstants.msgInvalidTargetSales);
    }
    final currentUid = _auth.currentUser?.uid;
    if (currentUid != null && currentUid == trimmedUid) {
      throw const FormatException(AppConstants.msgCannotToggleSelfOrAdmin);
    }

    await _firestore
        .collection(AppConstants.colUsers)
        .doc(trimmedUid)
        .update({'isActive': isActive});
  }

  /// Streams sales employees inside a company for the Admin.
  Stream<List<AppUser>> watchSalesEmployees(String companyId) {
    return _firestore
        .collection(AppConstants.colUsers)
        .where('companyId', isEqualTo: companyId)
        .where('role', isEqualTo: AppConstants.roleSales)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) => AppUser.fromFirestore(doc)).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

/// Stream of auth state changes (Firebase User)
final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

/// Stream of AppUser profile for the currently signed-in user
final currentUserProfileProvider = StreamProvider<AppUser?>((ref) {
  final authState = ref.watch(authStateProvider).value;
  if (authState == null) return Stream.value(null);

  final authRepo = ref.watch(authRepositoryProvider);
  return authRepo.watchUserProfile(authState.uid);
});

/// Stream of Sales employees for the current Admin's company
final adminSalesListProvider = StreamProvider.autoDispose<List<AppUser>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isAdmin) return const Stream.empty();

  final authRepo = ref.watch(authRepositoryProvider);
  return authRepo.watchSalesEmployees(profile.companyId);
});

/// Fetches the current authenticated user's company details
final currentCompanyProvider = FutureProvider.autoDispose<Company?>((ref) async {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || profile.companyId.isEmpty) return null;

  return ref.watch(authRepositoryProvider).fetchCompany(profile.companyId);
});
