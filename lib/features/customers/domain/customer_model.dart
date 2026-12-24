import 'package:cloud_firestore/cloud_firestore.dart';

class Customer {
  final String id;
  final String companyId;
  final String name;
  final String phone;
  final String phoneNormalized;
  final String? email;
  final String salesId;
  final String status;
  final String? projectId;
  final String? projectName;
  final String? unitId;
  final String? unitName;
  final double price;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Customer({
    required this.id,
    required this.companyId,
    required this.name,
    required this.phone,
    required this.phoneNormalized,
    this.email,
    required this.salesId,
    required this.status,
    this.projectId,
    this.projectName,
    this.unitId,
    this.unitName,
    required this.price,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Customer.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return Customer(
      id: doc.id,
      companyId: data['companyId'] as String? ?? '',
      name: data['name'] as String? ?? '',
      phone: data['phone'] as String? ?? '',
      phoneNormalized: data['phoneNormalized'] as String? ?? '',
      email: data['email'] as String?,
      salesId: data['salesId'] as String? ?? '',
      status: data['status'] as String? ?? 'fresh',
      projectId: data['projectId'] as String?,
      projectName: data['projectName'] as String?,
      unitId: data['unitId'] as String?,
      unitName: data['unitName'] as String?,
      price: (data['price'] as num?)?.toDouble() ?? 0.0,
      notes: data['notes'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'companyId': companyId,
      'name': name,
      'phone': phone,
      'phoneNormalized': phoneNormalized,
      if (email != null && email!.isNotEmpty) 'email': email,
      'salesId': salesId,
      'status': status,
      if (projectId != null) 'projectId': projectId,
      if (projectName != null) 'projectName': projectName,
      if (unitId != null) 'unitId': unitId,
      if (unitName != null) 'unitName': unitName,
      'price': price,
      if (notes != null) 'notes': notes,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Customer copyWith({
    String? name,
    String? phone,
    String? phoneNormalized,
    String? email,
    String? salesId,
    String? status,
    String? projectId,
    String? projectName,
    String? unitId,
    String? unitName,
    double? price,
    String? notes,
    DateTime? updatedAt,
  }) {
    return Customer(
      id: id,
      companyId: companyId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      phoneNormalized: phoneNormalized ?? this.phoneNormalized,
      email: email ?? this.email,
      salesId: salesId ?? this.salesId,
      status: status ?? this.status,
      projectId: projectId ?? this.projectId,
      projectName: projectName ?? this.projectName,
      unitId: unitId ?? this.unitId,
      unitName: unitName ?? this.unitName,
      price: price ?? this.price,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }
}
