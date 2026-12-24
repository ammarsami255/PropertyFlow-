import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../constants/shared_integration_constants.dart';

/// Configuration and authentication manager for the dedicated Shared Integration Firebase project.
///
/// Security & Architectural Rules:
/// - Connects to a third, dedicated Firebase project without modifying the primary Firebase project.
/// - Does not require Cloud Functions, Cloud Run, or any paid service.
/// - Uses secondary [FirebaseApp] named instance [SharedIntegrationConstants.secondaryFirebaseAppName].
/// - NEVER embeds hardcoded credentials, service-account keys, or secrets in client source code.
/// - Supports runtime-injected credentials (--dart-define) or user-entered credentials.
class SharedFirebaseConfig {
  SharedFirebaseConfig._();

  /// Default options for the shared integration project.
  /// Note: Firebase Client API keys and App IDs are public client identification tokens,
  /// not authorization secrets. Authorization is strictly enforced by Firestore Security Rules.
  static const FirebaseOptions _defaultSharedOptions = FirebaseOptions(
    apiKey: String.fromEnvironment(
      'SHARED_FIREBASE_API_KEY',
      defaultValue: 'AIzaSyCWKOHtXUoX0MRU9zzOPEL-PJv9lyZKSvQ',
    ),
    appId: String.fromEnvironment(
      'SHARED_FIREBASE_APP_ID',
      defaultValue: '1:765431229546:web:730c500ed5aa07e721ae13',
    ),
    messagingSenderId: String.fromEnvironment(
      'SHARED_FIREBASE_SENDER_ID',
      defaultValue: '765431229546',
    ),
    projectId: String.fromEnvironment(
      'SHARED_FIREBASE_PROJECT_ID',
      defaultValue: 'propertyflow-integration',
    ),
    authDomain: 'propertyflow-integration.firebaseapp.com',
    storageBucket: 'propertyflow-integration.firebasestorage.app',
  );

  static FirebaseOptions get options => _defaultSharedOptions;

  /// Retrieves or initializes the dedicated secondary [FirebaseApp].
  static Future<FirebaseApp> getOrCreateApp({FirebaseOptions? customOptions}) async {
    for (final app in Firebase.apps) {
      if (app.name == SharedIntegrationConstants.secondaryFirebaseAppName) {
        return app;
      }
    }

    final targetOptions = customOptions ?? options;
    final app = await Firebase.initializeApp(
      name: SharedIntegrationConstants.secondaryFirebaseAppName,
      options: targetOptions,
    );

    // Optional emulator support for integration tests
    const useEmulator = bool.fromEnvironment('USE_SHARED_EMULATOR', defaultValue: false);
    if (useEmulator) {
      try {
        final host = const String.fromEnvironment('SHARED_EMULATOR_HOST', defaultValue: 'localhost');
        FirebaseAuth.instanceFor(app: app).useAuthEmulator(host, 9099);
        FirebaseFirestore.instanceFor(app: app).useFirestoreEmulator(host, 8085);
      } catch (e) {
        debugPrint('Notice: Shared emulator already initialized or unavailable: $e');
      }
    }

    return app;
  }

  /// Returns the dedicated [FirebaseAuth] instance bound to the shared project.
  static FirebaseAuth getAuth(FirebaseApp app) {
    return FirebaseAuth.instanceFor(app: app);
  }

  /// Returns the dedicated [FirebaseFirestore] instance bound to the shared project.
  static FirebaseFirestore getFirestore(FirebaseApp app) {
    return FirebaseFirestore.instanceFor(app: app);
  }

  /// Authenticates against the shared integration project using provided credentials.
  static Future<UserCredential> signInToSharedHub({
    required FirebaseApp app,
    required String email,
    required String password,
  }) async {
    final auth = getAuth(app);
    return await auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Signs out from the shared integration project.
  static Future<void> signOutSharedHub(FirebaseApp app) async {
    final auth = getAuth(app);
    await auth.signOut();
  }

  /// Automatically attempts sign-in if runtime environment credentials are provided,
  /// or returns existing currentUser.
  static Future<User?> ensureAuthenticated({required FirebaseApp app}) async {
    final auth = getAuth(app);
    if (auth.currentUser != null) {
      return auth.currentUser;
    }

    const envEmail = String.fromEnvironment('SHARED_AUTH_EMAIL', defaultValue: '');
    const envPassword = String.fromEnvironment('SHARED_AUTH_PASSWORD', defaultValue: '');

    if (envEmail.isNotEmpty && envPassword.isNotEmpty) {
      try {
        final cred = await auth.signInWithEmailAndPassword(
          email: envEmail.trim(),
          password: envPassword,
        );
        return cred.user;
      } catch (e) {
        debugPrint('Warning: Auto-authentication to shared hub via environment failed: $e');
      }
    }
    return null;
  }
}
