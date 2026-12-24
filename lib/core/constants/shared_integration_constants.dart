/// Constants for the dedicated cross-system shared Firebase integration.
class SharedIntegrationConstants {
  SharedIntegrationConstants._();

  /// Named Firebase App instance for secondary multi-project binding.
  static const String secondaryFirebaseAppName = 'integration_bridge';

  /// Collections in the dedicated shared Firebase project.
  static const String colSharedUnits = 'sharedUnits';
  static const String colCompanyMappings = 'company_mappings';
  static const String colMembers = 'members';
  static const String colCompanies = 'companies';

  /// Integration Statuses
  static const String statusActive = 'active';
  static const String statusDeletedByDeveloper = 'deleted_by_developer';
  static const String statusPending = 'pending';
  static const String statusMismatch = 'mismatch';

  /// Exact Arabic status label required by specification for units deleted by developer.
  static const String msgUnitDeletedByDeveloper = 'تم مسح الوحدة بواسطة المطور';

  /// Default currency
  static const String defaultCurrency = 'ج.م';
}
