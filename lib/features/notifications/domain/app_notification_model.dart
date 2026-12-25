import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/constants/app_constants.dart';

/// In-app notification model stored at `notifications/{notificationId}` or
/// synthesized client-side from active customer follow-ups (`isDerived: true`).
class AppNotification {
  final String id;
  final String companyId;
  final String recipientId;
  final String type;
  final String customerId;
  final String title;
  final String body;
  final bool isRead;
  final bool isDismissed;
  final DateTime? readAt;
  final DateTime createdAt;
  final bool isDerived;

  const AppNotification({
    required this.id,
    required this.companyId,
    required this.recipientId,
    required this.type,
    required this.customerId,
    required this.title,
    required this.body,
    this.isRead = false,
    this.isDismissed = false,
    this.readAt,
    required this.createdAt,
    this.isDerived = false,
  });

  bool get isReassigned => type == AppConstants.notifReassigned;

  bool get isFollowUp =>
      type == AppConstants.notifFollowUpApproaching ||
      type == AppConstants.notifFollowUpOverdue;

  /// Deterministic ID for a reassignment event.
  /// Uses the pre-reassign customer `updatedAt` timestamp so retries of the
  /// same reassign never duplicate, while a later reassignment creates a fresh
  /// notification.
  static String buildReassignedId({
    required String recipientId,
    required String customerId,
    required int updatedAtMs,
  }) {
    return 'reassigned_${recipientId.trim()}_${customerId.trim()}_$updatedAtMs';
  }

  /// Deterministic ID for a client-derived follow-up notification or its
  /// persisted read/dismiss receipt.
  static String buildFollowUpId({
    required String type,
    required String recipientId,
    required String customerId,
    required int nextFollowUpAtMs,
  }) {
    final prefix = switch (type) {
      AppConstants.notifFollowUpApproaching => 'fu_approaching',
      AppConstants.notifFollowUpOverdue => 'fu_overdue',
      _ => throw ArgumentError.value(
          type,
          'type',
          'Unsupported follow-up notification type',
        ),
    };
    return '${prefix}_${recipientId.trim()}_${customerId.trim()}_$nextFollowUpAtMs';
  }

  /// Safe map-based deserialization resilient to malformed/missing fields.
  factory AppNotification.fromMap(
    String id,
    Map<String, dynamic> data, {
    DateTime? fallbackCreatedAt,
    bool isDerived = false,
  }) {
    final fallback = fallbackCreatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    return AppNotification(
      id: id,
      companyId: _asString(data['companyId']),
      recipientId: _asString(data['recipientId']),
      type: _asEnum(data['type'], AppConstants.allNotificationTypes) ??
          AppConstants.notifFollowUpApproaching,
      customerId: _asString(data['customerId']),
      title: _asString(data['title']),
      body: _asString(data['body']),
      isRead: data['isRead'] == true,
      isDismissed: data['isDismissed'] == true,
      readAt: _asDateTime(data['readAt']),
      createdAt: _asDateTime(data['createdAt']) ?? fallback,
      isDerived: isDerived,
    );
  }

  factory AppNotification.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final fallback = doc.metadata.hasPendingWrites
        ? DateTime.now()
        : DateTime.fromMillisecondsSinceEpoch(0);
    return AppNotification.fromMap(
      doc.id,
      doc.data() ?? const {},
      fallbackCreatedAt: fallback,
      isDerived: false,
    );
  }

  /// Exact 10-key Firestore create payload matching `firestore.rules`.
  Map<String, dynamic> toCreateMap() {
    final effectiveIsRead = isDismissed ? true : isRead;
    return {
      'companyId': companyId,
      'recipientId': recipientId,
      'type': type,
      'customerId': customerId,
      'title': title,
      'body': body,
      'isRead': effectiveIsRead,
      'isDismissed': isDismissed,
      'readAt': effectiveIsRead ? FieldValue.serverTimestamp() : null,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }

  AppNotification copyWith({
    String? companyId,
    String? recipientId,
    String? type,
    String? customerId,
    String? title,
    String? body,
    bool? isRead,
    bool? isDismissed,
    DateTime? readAt,
    DateTime? createdAt,
    bool? isDerived,
    bool clearReadAt = false,
  }) {
    return AppNotification(
      id: id,
      companyId: companyId ?? this.companyId,
      recipientId: recipientId ?? this.recipientId,
      type: type ?? this.type,
      customerId: customerId ?? this.customerId,
      title: title ?? this.title,
      body: body ?? this.body,
      isRead: isRead ?? this.isRead,
      isDismissed: isDismissed ?? this.isDismissed,
      readAt: clearReadAt ? null : (readAt ?? this.readAt),
      createdAt: createdAt ?? this.createdAt,
      isDerived: isDerived ?? this.isDerived,
    );
  }

  static String _asString(dynamic value) => value is String ? value : '';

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
