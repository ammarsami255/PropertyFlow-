import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/constants/app_constants.dart';

/// Immutable, append-only activity timeline entry stored at
/// `customers/{customerId}/activities/{activityId}`.
///
/// Uses flat nullable scalar fields (`oldValue`, `newValue`) instead of an
/// open-ended metadata map ([SEC-05], [SEC-12]).
class CustomerActivity {
  final String id;
  final String companyId;
  final String customerId;
  final String type;
  final String actorId;
  final String actorName;
  final String summary;
  final String? oldValue;
  final String? newValue;
  final DateTime createdAt;

  const CustomerActivity({
    required this.id,
    required this.companyId,
    required this.customerId,
    required this.type,
    required this.actorId,
    required this.actorName,
    required this.summary,
    this.oldValue,
    this.newValue,
    required this.createdAt,
  });

  /// Safe map-based deserialization resilient to malformed/missing fields ([SEC-14]).
  factory CustomerActivity.fromMap(
    String id,
    Map<String, dynamic> data, {
    DateTime? fallbackCreatedAt,
  }) {
    final fallback = fallbackCreatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    return CustomerActivity(
      id: id,
      companyId: _asString(data['companyId']),
      customerId: _asString(data['customerId']),
      type: _asEnum(data['type'], AppConstants.allActivityTypes) ??
          AppConstants.activityNote,
      actorId: _asString(data['actorId']),
      actorName: _asString(data['actorName']),
      summary: _asString(data['summary']),
      oldValue: _asOptionalString(data['oldValue']),
      newValue: _asOptionalString(data['newValue']),
      createdAt: _asDateTime(data['createdAt']) ?? fallback,
    );
  }

  factory CustomerActivity.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final fallback = doc.metadata.hasPendingWrites
        ? DateTime.now()
        : DateTime.fromMillisecondsSinceEpoch(0);
    return CustomerActivity.fromMap(
      doc.id,
      doc.data() ?? const {},
      fallbackCreatedAt: fallback,
    );
  }

  /// Firestore write map using `FieldValue.serverTimestamp()` for `createdAt`.
  /// Exact flat keys match `firestore.rules` allowlist ([SEC-05]).
  Map<String, dynamic> toCreateMap() {
    return {
      'companyId': companyId,
      'customerId': customerId,
      'type': type,
      'actorId': actorId,
      'actorName': actorName,
      'summary': summary,
      if (oldValue != null && oldValue!.isNotEmpty) 'oldValue': oldValue,
      if (newValue != null && newValue!.isNotEmpty) 'newValue': newValue,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }

  /// Pure map representation with concrete `Timestamp` (for unit tests/serialization).
  Map<String, dynamic> toMap() {
    return {
      'companyId': companyId,
      'customerId': customerId,
      'type': type,
      'actorId': actorId,
      'actorName': actorName,
      'summary': summary,
      if (oldValue != null && oldValue!.isNotEmpty) 'oldValue': oldValue,
      if (newValue != null && newValue!.isNotEmpty) 'newValue': newValue,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  static String _asString(dynamic value) => value is String ? value : '';

  static String? _asOptionalString(dynamic value) {
    if (value is String && value.isNotEmpty) return value;
    return null;
  }

  static String? _asEnum(dynamic value, List<String> allowed) {
    if (value is String && allowed.contains(value)) return value;
    return null;
  }

  static DateTime? _asDateTime(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
