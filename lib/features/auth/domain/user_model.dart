import 'package:cloud_firestore/cloud_firestore.dart';

class AppUser {
  final String uid;
  final String name;
  final String email;
  final String companyId;
  final String role; // 'admin' | 'sales' | '' (fail-closed)
  final bool isActive;
  final DateTime createdAt;

  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.companyId,
    required this.role,
    required this.isActive,
    required this.createdAt,
  });

  bool get isAdmin => role == 'admin';
  bool get isSales => role == 'sales';

  /// Safe map-based deserialization with fail-closed auth defaults ([SEC-14]).
  /// Missing or malformed `isActive` defaults to `false`; `role` defaults to `''`.
  factory AppUser.fromMap(String uid, Map<String, dynamic> data) {
    return AppUser(
      uid: uid,
      name: _asString(data['name']),
      email: _asString(data['email']),
      companyId: _asString(data['companyId']),
      role: _asString(data['role']),
      isActive: data['isActive'] is bool ? data['isActive'] as bool : false,
      createdAt: _asDateTime(data['createdAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  factory AppUser.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    return AppUser.fromMap(doc.id, doc.data() ?? const {});
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'email': email,
      'companyId': companyId,
      'role': role,
      'isActive': isActive,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  AppUser copyWith({
    String? name,
    String? email,
    String? companyId,
    String? role,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return AppUser(
      uid: uid,
      name: name ?? this.name,
      email: email ?? this.email,
      companyId: companyId ?? this.companyId,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  static String _asString(dynamic value) => value is String ? value : '';

  static DateTime? _asDateTime(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
