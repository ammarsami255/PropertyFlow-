import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/constants/app_constants.dart';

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
  final String? leadSource;
  final String? leadSourceNote;
  final String? lostReason;
  final String? lostReasonNote;
  final DateTime? nextFollowUpAt;
  final String? followUpType;
  final String? followUpNote;
  final bool isArchived;
  final DateTime? archivedAt;
  final String? archivedBy;
  final DateTime? firstContactedAt;
  final DateTime? closedAt;
  final DateTime? lostAt;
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
    this.leadSource,
    this.leadSourceNote,
    this.lostReason,
    this.lostReasonNote,
    this.nextFollowUpAt,
    this.followUpType,
    this.followUpNote,
    this.isArchived = false,
    this.archivedAt,
    this.archivedBy,
    this.firstContactedAt,
    this.closedAt,
    this.lostAt,
    required this.createdAt,
    required this.updatedAt,
  });

  // Follow-up state helpers (mutually exclusive & exhaustive when hasFollowUp is true)
  bool get hasFollowUp => nextFollowUpAt != null;

  bool isFollowUpOverdueAt(DateTime now) {
    final due = nextFollowUpAt;
    if (due == null) return false;
    return due.toLocal().isBefore(now.toLocal());
  }

  bool isFollowUpDueTodayAt(DateTime now) {
    final due = nextFollowUpAt;
    if (due == null) return false;
    final localDue = due.toLocal();
    final localNow = now.toLocal();
    if (localDue.isBefore(localNow)) return false;
    final endOfToday = DateTime(localNow.year, localNow.month, localNow.day + 1);
    return localDue.isBefore(endOfToday);
  }

  bool isFollowUpUpcomingAt(DateTime now) {
    final due = nextFollowUpAt;
    if (due == null) return false;
    final localDue = due.toLocal();
    final localNow = now.toLocal();
    final endOfToday = DateTime(localNow.year, localNow.month, localNow.day + 1);
    return !localDue.isBefore(endOfToday);
  }

  bool get isFollowUpOverdue => isFollowUpOverdueAt(DateTime.now());
  bool get isFollowUpDueToday => isFollowUpDueTodayAt(DateTime.now());
  bool get isFollowUpUpcoming => isFollowUpUpcomingAt(DateTime.now());

  /// Safe map-based deserialization resilient to legacy or malformed Firestore fields ([SEC-14]).
  factory Customer.fromMap(
    String id,
    Map<String, dynamic> data, {
    DateTime? fallbackTimestamp,
  }) {
    final fallback = fallbackTimestamp ?? DateTime.fromMillisecondsSinceEpoch(0);
    return Customer(
      id: id,
      companyId: _asString(data['companyId']),
      name: _asString(data['name']),
      phone: _asString(data['phone']),
      phoneNormalized: _asString(data['phoneNormalized']),
      email: _asOptionalString(data['email']),
      salesId: _asString(data['salesId']),
      status: _asEnum(data['status'], AppConstants.allStatuses) ??
          AppConstants.statusFresh,
      projectId: _asOptionalString(data['projectId']),
      projectName: _asOptionalString(data['projectName']),
      unitId: _asOptionalString(data['unitId']),
      unitName: _asOptionalString(data['unitName']),
      price: _asNonNegativeDouble(data['price']),
      notes: _asOptionalString(data['notes']),
      leadSource: _asEnum(data['leadSource'], AppConstants.allLeadSources),
      leadSourceNote: _asOptionalString(data['leadSourceNote']),
      lostReason: _asEnum(data['lostReason'], AppConstants.allLostReasons),
      lostReasonNote: _asOptionalString(data['lostReasonNote']),
      nextFollowUpAt: _asDateTime(data['nextFollowUpAt']),
      followUpType: _asEnum(data['followUpType'], AppConstants.allFollowUpTypes),
      followUpNote: _asOptionalString(data['followUpNote']),
      isArchived: data['isArchived'] == true,
      archivedAt: _asDateTime(data['archivedAt']),
      archivedBy: _asOptionalString(data['archivedBy']),
      firstContactedAt: _asDateTime(data['firstContactedAt']),
      closedAt: _asDateTime(data['closedAt']),
      lostAt: _asDateTime(data['lostAt']),
      createdAt: _asDateTime(data['createdAt']) ?? fallback,
      updatedAt: _asDateTime(data['updatedAt']) ?? fallback,
    );
  }

  factory Customer.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final fallback = doc.metadata.hasPendingWrites
        ? DateTime.now()
        : DateTime.fromMillisecondsSinceEpoch(0);
    return Customer.fromMap(
      doc.id,
      doc.data() ?? const {},
      fallbackTimestamp: fallback,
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
      if (projectId != null && projectId!.isNotEmpty) 'projectId': projectId,
      if (projectName != null && projectName!.isNotEmpty)
        'projectName': projectName,
      if (unitId != null && unitId!.isNotEmpty) 'unitId': unitId,
      if (unitName != null && unitName!.isNotEmpty) 'unitName': unitName,
      'price': price,
      if (notes != null && notes!.isNotEmpty) 'notes': notes,
      if (leadSource != null && leadSource!.isNotEmpty)
        'leadSource': leadSource,
      if (leadSourceNote != null && leadSourceNote!.isNotEmpty)
        'leadSourceNote': leadSourceNote,
      if (lostReason != null && lostReason!.isNotEmpty)
        'lostReason': lostReason,
      if (lostReasonNote != null && lostReasonNote!.isNotEmpty)
        'lostReasonNote': lostReasonNote,
      if (nextFollowUpAt != null)
        'nextFollowUpAt': Timestamp.fromDate(nextFollowUpAt!),
      if (followUpType != null && followUpType!.isNotEmpty)
        'followUpType': followUpType,
      if (followUpNote != null && followUpNote!.isNotEmpty)
        'followUpNote': followUpNote,
      'isArchived': isArchived,
      if (archivedAt != null) 'archivedAt': Timestamp.fromDate(archivedAt!),
      if (archivedBy != null && archivedBy!.isNotEmpty)
        'archivedBy': archivedBy,
      if (firstContactedAt != null)
        'firstContactedAt': Timestamp.fromDate(firstContactedAt!),
      if (closedAt != null) 'closedAt': Timestamp.fromDate(closedAt!),
      if (lostAt != null) 'lostAt': Timestamp.fromDate(lostAt!),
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
    String? leadSource,
    String? leadSourceNote,
    String? lostReason,
    String? lostReasonNote,
    DateTime? nextFollowUpAt,
    String? followUpType,
    String? followUpNote,
    bool? isArchived,
    DateTime? archivedAt,
    String? archivedBy,
    DateTime? firstContactedAt,
    DateTime? closedAt,
    DateTime? lostAt,
    DateTime? updatedAt,
    bool clearEmail = false,
    bool clearProject = false,
    bool clearUnit = false,
    bool clearNotes = false,
    bool clearLeadSource = false,
    bool clearLostReason = false,
    bool clearFollowUp = false,
    bool clearArchive = false,
    bool clearClosedAt = false,
    bool clearLostAt = false,
  }) {
    return Customer(
      id: id,
      companyId: companyId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      phoneNormalized: phoneNormalized ?? this.phoneNormalized,
      email: clearEmail ? null : (email ?? this.email),
      salesId: salesId ?? this.salesId,
      status: status ?? this.status,
      projectId: clearProject ? null : (projectId ?? this.projectId),
      projectName: clearProject ? null : (projectName ?? this.projectName),
      unitId: clearUnit ? null : (unitId ?? this.unitId),
      unitName: clearUnit ? null : (unitName ?? this.unitName),
      price: price ?? this.price,
      notes: clearNotes ? null : (notes ?? this.notes),
      leadSource: clearLeadSource ? null : (leadSource ?? this.leadSource),
      leadSourceNote:
          clearLeadSource ? null : (leadSourceNote ?? this.leadSourceNote),
      lostReason: clearLostReason ? null : (lostReason ?? this.lostReason),
      lostReasonNote:
          clearLostReason ? null : (lostReasonNote ?? this.lostReasonNote),
      nextFollowUpAt:
          clearFollowUp ? null : (nextFollowUpAt ?? this.nextFollowUpAt),
      followUpType: clearFollowUp ? null : (followUpType ?? this.followUpType),
      followUpNote: clearFollowUp ? null : (followUpNote ?? this.followUpNote),
      isArchived: clearArchive ? false : (isArchived ?? this.isArchived),
      archivedAt: clearArchive ? null : (archivedAt ?? this.archivedAt),
      archivedBy: clearArchive ? null : (archivedBy ?? this.archivedBy),
      // Write-once: never cleared or overwritten once set.
      firstContactedAt: this.firstContactedAt ?? firstContactedAt,
      closedAt: clearClosedAt ? null : (closedAt ?? this.closedAt),
      lostAt: clearLostAt ? null : (lostAt ?? this.lostAt),
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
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

  static double _asNonNegativeDouble(dynamic value) {
    double? parsed;
    if (value is num) {
      parsed = value.toDouble();
    } else if (value is String) {
      parsed = double.tryParse(value.replaceAll(',', '').trim());
    }
    if (parsed == null || !parsed.isFinite || parsed < 0) return 0.0;
    return parsed;
  }

  static DateTime? _asDateTime(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
