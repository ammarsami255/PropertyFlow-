import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../core/constants/shared_integration_constants.dart';
import '../../../../core/utils/company_normalizer.dart';

/// Represents an explicit company mapping record stored in the shared integration project.
///
/// Enforces that integration between a Real Estate source developer company and
/// a CRM marketing/sales company is strictly verified and bounded to the same business entity.
class CompanyMappingModel {
  final String id;
  final String sharedCompanyId;
  final String sourceCompanyId;
  final String sourceCompanyName;
  final String normalizedSourceCompanyName;
  final String crmCompanyId;
  final String crmCompanyName;
  final String normalizedCrmCompanyName;
  final bool verified;
  final String status; // 'active', 'pending', 'mismatch'
  final DateTime? verifiedAt;

  const CompanyMappingModel({
    required this.id,
    required this.sharedCompanyId,
    required this.sourceCompanyId,
    required this.sourceCompanyName,
    required this.normalizedSourceCompanyName,
    required this.crmCompanyId,
    required this.crmCompanyName,
    required this.normalizedCrmCompanyName,
    required this.verified,
    required this.status,
    this.verifiedAt,
  });

  bool get isActiveAndVerified =>
      verified && status == SharedIntegrationConstants.statusActive;

  /// Verifies whether the normalized company names match.
  bool validateNamesMatch() {
    return CompanyNormalizer.areMatching(
      sourceCompanyName,
      crmCompanyName,
    );
  }

  factory CompanyMappingModel.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return CompanyMappingModel.fromMap(doc.id, data);
  }

  factory CompanyMappingModel.fromMap(
      String docId, Map<String, dynamic> data) {
    return CompanyMappingModel(
      id: docId,
      sharedCompanyId: data['sharedCompanyId'] as String? ?? '',
      sourceCompanyId: data['sourceCompanyId'] as String? ?? '',
      sourceCompanyName: data['sourceCompanyName'] as String? ?? '',
      normalizedSourceCompanyName:
          data['normalizedSourceCompanyName'] as String? ?? '',
      crmCompanyId: data['crmCompanyId'] as String? ?? '',
      crmCompanyName: data['crmCompanyName'] as String? ?? '',
      normalizedCrmCompanyName:
          data['normalizedCrmCompanyName'] as String? ?? '',
      verified: (data['verified'] as bool?) ??
          (data['status'] == SharedIntegrationConstants.statusActive ||
              data['verifiedAt'] != null),
      status: data['status'] as String? ??
          SharedIntegrationConstants.statusPending,
      verifiedAt: (data['verifiedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'sharedCompanyId': sharedCompanyId,
      'sourceCompanyId': sourceCompanyId,
      'sourceCompanyName': sourceCompanyName,
      'normalizedSourceCompanyName': normalizedSourceCompanyName,
      'crmCompanyId': crmCompanyId,
      'crmCompanyName': crmCompanyName,
      'normalizedCrmCompanyName': normalizedCrmCompanyName,
      'verified': verified,
      'status': status,
      if (verifiedAt != null) 'verifiedAt': Timestamp.fromDate(verifiedAt!),
    };
  }
}
