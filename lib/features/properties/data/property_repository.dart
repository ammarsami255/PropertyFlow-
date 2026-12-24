import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/property_models.dart';

class PropertyRepository {
  final FirebaseFirestore _firestore;

  PropertyRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  Stream<List<Project>> watchProjects(String companyId) {
    return _firestore
        .collection(AppConstants.colProjects)
        .where('companyId', isEqualTo: companyId)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Project.fromFirestore(doc)).toList());
  }

  Stream<List<Unit>> watchUnitsForProject(String companyId, String projectId) {
    return _firestore
        .collection(AppConstants.colUnits)
        .where('companyId', isEqualTo: companyId)
        .where('projectId', isEqualTo: projectId)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Unit.fromFirestore(doc)).toList());
  }

  Stream<List<Unit>> watchAllUnits(String companyId) {
    return _firestore
        .collection(AppConstants.colUnits)
        .where('companyId', isEqualTo: companyId)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Unit.fromFirestore(doc)).toList());
  }

  Future<String> addProject({
    required String companyId,
    required String name,
  }) async {
    final docRef = _firestore.collection(AppConstants.colProjects).doc();
    final project = Project(
      id: docRef.id,
      companyId: companyId,
      name: name.trim(),
    );
    await docRef.set(project.toMap());
    return docRef.id;
  }

  Future<String> addUnit({
    required String companyId,
    required String projectId,
    required String projectName,
    required String name,
    required double price,
  }) async {
    final docRef = _firestore.collection(AppConstants.colUnits).doc();
    final unit = Unit(
      id: docRef.id,
      companyId: companyId,
      projectId: projectId,
      projectName: projectName,
      name: name.trim(),
      price: price,
    );
    await docRef.set(unit.toMap());
    return docRef.id;
  }
}

final propertyRepositoryProvider = Provider<PropertyRepository>((ref) {
  return PropertyRepository();
});

final projectsProvider = StreamProvider.autoDispose<List<Project>>((ref) {
  final user = ref.watch(currentUserProfileProvider).value;
  if (user == null) return const Stream.empty();

  return ref.watch(propertyRepositoryProvider).watchProjects(user.companyId);
});

final allUnitsProvider = StreamProvider.autoDispose<List<Unit>>((ref) {
  final user = ref.watch(currentUserProfileProvider).value;
  if (user == null) return const Stream.empty();

  return ref.watch(propertyRepositoryProvider).watchAllUnits(user.companyId);
});
