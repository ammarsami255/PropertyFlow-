import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../core/constants/shared_integration_constants.dart';

/// Represents a sanitized, text-and-numeric-only property unit synchronized
/// in the shared integration Firebase project.
///
/// Under zero-tolerance security and free-tier quotas:
/// - Strictly excludes image URLs, image bytes, attachments, documents, or files.
/// - Preserves stable source unit and project identifiers.
/// - Retains historical snapshot even after deletion in the source system.
class SharedUnitModel {
  final String id; // Document ID: typically {companyId}_{sourceUnitId}
  final String companyId; // Verified shared company ID
  final String normalizedCompanyName;
  final String developerName;
  final String developerCode;
  final String sourceProjectId;
  final String sourceUnitId;
  final String projectName;
  final String unitNumber;
  final String unitType;
  final double area;
  final double price;
  final String currency;
  final String unitDetails;
  final String unitStatus;
  final String integrationStatus;
  final bool deletedByDeveloper;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  const SharedUnitModel({
    required this.id,
    required this.companyId,
    required this.normalizedCompanyName,
    required this.developerName,
    this.developerCode = '',
    required this.sourceProjectId,
    required this.sourceUnitId,
    required this.projectName,
    required this.unitNumber,
    required this.unitType,
    required this.area,
    required this.price,
    this.currency = SharedIntegrationConstants.defaultCurrency,
    required this.unitDetails,
    required this.unitStatus,
    this.integrationStatus = SharedIntegrationConstants.statusActive,
    this.deletedByDeveloper = false,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  /// True if the developer deleted this unit in the source system.
  bool get isDeleted =>
      deletedByDeveloper ||
      integrationStatus == SharedIntegrationConstants.statusDeletedByDeveloper;

  factory SharedUnitModel.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return SharedUnitModel.fromMap(doc.id, data);
  }

  factory SharedUnitModel.fromMap(String docId, Map<String, dynamic> data) {
    return SharedUnitModel(
      id: docId,
      companyId: data['companyId'] as String? ?? '',
      normalizedCompanyName: data['normalizedCompanyName'] as String? ?? '',
      developerName: data['developerName'] as String? ?? '',
      developerCode: data['developerCode'] as String? ?? '',
      sourceProjectId: data['sourceProjectId'] as String? ?? '',
      sourceUnitId: data['sourceUnitId'] as String? ?? '',
      projectName: data['projectName'] as String? ?? '',
      unitNumber: data['unitNumber'] as String? ?? '',
      unitType: data['unitType'] as String? ?? '',
      area: (data['area'] as num?)?.toDouble() ?? 0.0,
      price: (data['price'] as num?)?.toDouble() ?? 0.0,
      currency: data['currency'] as String? ??
          SharedIntegrationConstants.defaultCurrency,
      unitDetails: data['unitDetails'] as String? ?? '',
      unitStatus: data['unitStatus'] as String? ?? '',
      integrationStatus: data['integrationStatus'] as String? ??
          SharedIntegrationConstants.statusActive,
      deletedByDeveloper: data['deletedByDeveloper'] as bool? ?? false,
      createdAt:
          (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt:
          (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      deletedAt: (data['deletedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'companyId': companyId,
      'normalizedCompanyName': normalizedCompanyName,
      'developerName': developerName,
      'developerCode': developerCode,
      'sourceProjectId': sourceProjectId,
      'sourceUnitId': sourceUnitId,
      'projectName': projectName,
      'unitNumber': unitNumber,
      'unitType': unitType,
      'area': area,
      'price': price,
      'currency': currency,
      'unitDetails': unitDetails,
      'unitStatus': unitStatus,
      'integrationStatus': integrationStatus,
      'deletedByDeveloper': deletedByDeveloper,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
      if (deletedAt != null) 'deletedAt': Timestamp.fromDate(deletedAt!),
    };
  }
}
