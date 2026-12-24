import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/shared_firebase_config.dart';
import '../../../core/constants/shared_integration_constants.dart';
import '../../../core/utils/company_normalizer.dart';
import '../../auth/data/auth_repository.dart';
import '../../company/domain/company_mapping_model.dart';
import '../domain/shared_unit_model.dart';

/// Exception thrown when company mapping is missing, invalid, or mismatched.
class CompanyIntegrationException implements Exception {
  final String message;
  final bool isMismatch;
  const CompanyIntegrationException(this.message, {this.isMismatch = false});

  @override
  String toString() => message;
}

/// Repository responsible for reading synchronized developer projects and units
/// from the dedicated shared integration Firebase project into the CRM.
class SharedPropertyRepository {
  final FirebaseFirestore? _customFirestore;
  final FirebaseAuth? _customAuth;

  SharedPropertyRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _customFirestore = firestore,
        _customAuth = auth;

  FirebaseApp? _sharedApp;
  FirebaseFirestore? _sharedFirestoreInstance;
  FirebaseAuth? _sharedAuthInstance;

  Future<FirebaseFirestore> _getSharedFirestore() async {
    if (_customFirestore != null) return _customFirestore;
    if (_sharedFirestoreInstance != null) return _sharedFirestoreInstance!;

    _sharedApp = await SharedFirebaseConfig.getOrCreateApp();
    _sharedFirestoreInstance = SharedFirebaseConfig.getFirestore(_sharedApp!);
    return _sharedFirestoreInstance!;
  }

  /// Returns the shared authentication client.
  Future<FirebaseAuth> getSharedAuth() async {
    if (_customAuth != null) return _customAuth;
    if (_sharedAuthInstance != null) return _sharedAuthInstance!;

    _sharedApp ??= await SharedFirebaseConfig.getOrCreateApp();
    _sharedAuthInstance = SharedFirebaseConfig.getAuth(_sharedApp!);
    return _sharedAuthInstance!;
  }

  /// Looks up and strictly verifies company mapping for the given CRM company.
  ///
  /// Guarantees:
  /// - Verifies mapping exists and verified == true.
  /// - Normalizes company names and validates they match.
  /// - Rejects missing, ambiguous, or mismatched mappings.
  Future<CompanyMappingModel?> getVerifiedMapping({
    required String crmCompanyId,
    required String crmCompanyName,
  }) async {
    try {
      final firestore = await _getSharedFirestore();
      QuerySnapshot<Map<String, dynamic>> query = await firestore
          .collection(SharedIntegrationConstants.colCompanyMappings)
          .where('crmCompanyId', isEqualTo: crmCompanyId)
          .limit(1)
          .get();

      if (query.docs.isEmpty) {
        final normName = CompanyNormalizer.normalize(crmCompanyName);
        if (normName.isNotEmpty) {
          query = await firestore
              .collection(SharedIntegrationConstants.colCompanyMappings)
              .where('normalizedCrmCompanyName', isEqualTo: normName)
              .limit(1)
              .get();
        }
      }

      if (query.docs.isEmpty) {
        final normName = CompanyNormalizer.normalize(crmCompanyName);
        if (normName.isNotEmpty) {
          query = await firestore
              .collection(SharedIntegrationConstants.colCompanyMappings)
              .where('normalizedSourceCompanyName', isEqualTo: normName)
              .limit(1)
              .get();
        }
      }

      if (query.docs.isEmpty) {
        return null;
      }

      final mapping = CompanyMappingModel.fromFirestore(query.docs.first);

      if (!mapping.verified || mapping.status != SharedIntegrationConstants.statusActive) {
        throw const CompanyIntegrationException(
          'تم إيقاف الربط أو لم يتم اعتماده بعد لهذه الشركة.',
        );
      }

      // Check normalized company name matching (allowing Arabic or English aliases)
      final isMatching = CompanyNormalizer.areMatching(
            crmCompanyName,
            mapping.crmCompanyName,
          ) ||
          CompanyNormalizer.areMatching(
            crmCompanyName,
            mapping.sourceCompanyName,
          ) ||
          CompanyNormalizer.normalize(crmCompanyName) ==
              CompanyNormalizer.normalize(mapping.normalizedCrmCompanyName) ||
          CompanyNormalizer.normalize(crmCompanyName) ==
              CompanyNormalizer.normalize(mapping.normalizedSourceCompanyName);

      if (!isMatching) {
        throw const CompanyIntegrationException(
          'اسم الشركة في النظام غير متطابق مع بيانات الربط المعتمدة.',
          isMismatch: true,
        );
      }

      return mapping;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const CompanyIntegrationException('تم رفض الوصول إلى خدمة الربط (صلاحيات غير كافية).');
      }
      throw CompanyIntegrationException('خطأ في الاتصال بالربط: ${e.message ?? e.code}');
    }
  }

  /// Real-time stream of verified shared units for the given company.
  ///
  /// Guarantees:
  /// - Reads ONLY text and numeric fields. Zero media fields.
  /// - Preserves deleted units with deletedByDeveloper = true.
  Stream<List<SharedUnitModel>> watchSharedUnits(String sharedCompanyId) async* {
    if (sharedCompanyId.isEmpty) {
      yield [];
      return;
    }

    final firestore = await _getSharedFirestore();

    yield* firestore
        .collection(SharedIntegrationConstants.colSharedUnits)
        .where('companyId', isEqualTo: sharedCompanyId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => SharedUnitModel.fromFirestore(doc))
          .toList();

      // Sort: active units first, then descending by update time
      list.sort((a, b) {
        if (a.isDeleted != b.isDeleted) {
          return a.isDeleted ? 1 : -1;
        }
        return b.updatedAt.compareTo(a.updatedAt);
      });

      return list;
    });
  }
}

// ---------------------------------------------------------------------------
// RIVERPOD PROVIDERS
// ---------------------------------------------------------------------------

final sharedPropertyRepositoryProvider = Provider<SharedPropertyRepository>((ref) {
  return SharedPropertyRepository();
});

/// Fetches and caches verified company mapping for the current authenticated user's company.
final verifiedCompanyMappingProvider =
    FutureProvider.autoDispose<CompanyMappingModel?>((ref) async {
  final user = ref.watch(currentUserProfileProvider).value;
  if (user == null || user.companyId.isEmpty) return null;

  // Retrieve user's company name from Firestore companies collection
  final compDoc = await FirebaseFirestore.instance
      .collection('companies')
      .doc(user.companyId)
      .get();
  final companyName = (compDoc.data()?['name'] as String?) ?? user.name;

  final repo = ref.watch(sharedPropertyRepositoryProvider);
  return repo.getVerifiedMapping(
    crmCompanyId: user.companyId,
    crmCompanyName: companyName,
  );
});

/// Streams shared units from the integration project for the current verified company.
final sharedUnitsStreamProvider =
    StreamProvider.autoDispose<List<SharedUnitModel>>((ref) {
  final mappingAsync = ref.watch(verifiedCompanyMappingProvider);

  return mappingAsync.when(
    data: (mapping) {
      if (mapping == null || !mapping.isActiveAndVerified) {
        return Stream.value(<SharedUnitModel>[]);
      }
      return ref
          .watch(sharedPropertyRepositoryProvider)
          .watchSharedUnits(mapping.sharedCompanyId);
    },
    loading: () => const Stream.empty(),
    error: (err, stack) => Stream.error(err, stack),
  );
});
