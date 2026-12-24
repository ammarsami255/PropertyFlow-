import 'package:cloud_firestore/cloud_firestore.dart';

class Project {
  final String id;
  final String companyId;
  final String name;

  const Project({
    required this.id,
    required this.companyId,
    required this.name,
  });

  factory Project.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return Project(
      id: doc.id,
      companyId: data['companyId'] as String? ?? '',
      name: data['name'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'companyId': companyId,
      'name': name,
    };
  }
}

class Unit {
  final String id;
  final String companyId;
  final String projectId;
  final String projectName;
  final String name;
  final double price;

  const Unit({
    required this.id,
    required this.companyId,
    required this.projectId,
    required this.projectName,
    required this.name,
    required this.price,
  });

  factory Unit.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return Unit(
      id: doc.id,
      companyId: data['companyId'] as String? ?? '',
      projectId: data['projectId'] as String? ?? '',
      projectName: data['projectName'] as String? ?? '',
      name: data['name'] as String? ?? '',
      price: (data['price'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'companyId': companyId,
      'projectId': projectId,
      'projectName': projectName,
      'name': name,
      'price': price,
    };
  }
}
