import 'package:flutter/material.dart';

/// Date-range presets used to filter operational team analytics.
///
/// Filtering applies to the customer cohort by `createdAt`.
enum AnalyticsDateRange {
  all,
  last7Days,
  last30Days,
  last90Days,
  custom;

  String get label {
    switch (this) {
      case AnalyticsDateRange.all:
        return 'الكل';
      case AnalyticsDateRange.last7Days:
        return 'آخر 7 أيام';
      case AnalyticsDateRange.last30Days:
        return 'آخر 30 يوماً';
      case AnalyticsDateRange.last90Days:
        return 'آخر 90 يوماً';
      case AnalyticsDateRange.custom:
        return 'مخصص';
    }
  }
}

/// Lightweight user descriptor keeping analytics domain free of Firebase imports.
class AnalyticsUserRef {
  final String uid;
  final String displayName;
  final bool isActive;

  const AnalyticsUserRef({
    required this.uid,
    required this.displayName,
    required this.isActive,
  });
}

/// Filter parameters for computing [TeamAnalyticsSummary].
class TeamAnalyticsFilter {
  final AnalyticsDateRange dateRange;
  final DateTimeRange? customRange;
  final String? salesId;
  final bool includeArchived;

  const TeamAnalyticsFilter({
    this.dateRange = AnalyticsDateRange.all,
    this.customRange,
    this.salesId,
    this.includeArchived = false,
  });

  TeamAnalyticsFilter copyWith({
    AnalyticsDateRange? dateRange,
    DateTimeRange? customRange,
    String? salesId,
    bool? includeArchived,
    bool clearCustomRange = false,
    bool clearSalesId = false,
  }) {
    return TeamAnalyticsFilter(
      dateRange: dateRange ?? this.dateRange,
      customRange: clearCustomRange ? null : (customRange ?? this.customRange),
      salesId: clearSalesId ? null : (salesId ?? this.salesId),
      includeArchived: includeArchived ?? this.includeArchived,
    );
  }
}

/// Per-source operational breakdown (including explicit `'unspecified'` bucket).
class LeadSourceMetric {
  static const String unspecifiedKey = 'unspecified';
  static const String unspecifiedLabel = 'غير محدد';

  final String key;
  final String label;
  final int total;
  final int closed;
  final int lost;

  /// Ratio in `[0.0, 1.0]`, or `null` when [total] is 0.
  final double? conversionRate;

  const LeadSourceMetric({
    required this.key,
    required this.label,
    required this.total,
    required this.closed,
    required this.lost,
    required this.conversionRate,
  });
}

/// Per-lost-reason breakdown (including explicit `'unspecified'` bucket).
class LostReasonMetric {
  static const String unspecifiedKey = 'unspecified';
  static const String unspecifiedLabel = 'غير محدد';

  final String key;
  final String label;
  final int count;

  /// Ratio in `[0.0, 1.0]` of all lost customers, or `null` when total lost is 0.
  final double? shareOfLost;

  const LostReasonMetric({
    required this.key,
    required this.label,
    required this.count,
    required this.shareOfLost,
  });
}

/// Per-salesperson operational breakdown attributed to the customer's current `salesId`.
class SalespersonMetric {
  final String salesId;
  final String displayName;
  final bool isActive;
  final int total;
  final int closed;
  final int lost;

  /// In-progress customers in the filtered set (`status != closed && status != lost`).
  final int active;

  /// Ratio in `[0.0, 1.0]`, or `null` when [total] is 0.
  final double? conversionRate;

  /// Sum of quoted `customer.price` for closed deals — NOT actual revenue or ROI.
  final double closedQuotedPriceTotal;

  /// Average `firstContactedAt - createdAt` from valid forward-only samples only.
  final Duration? avgFirstResponseDuration;
  final int firstResponseSampleCount;

  const SalespersonMetric({
    required this.salesId,
    required this.displayName,
    required this.isActive,
    required this.total,
    required this.closed,
    required this.lost,
    required this.active,
    required this.conversionRate,
    required this.closedQuotedPriceTotal,
    required this.avgFirstResponseDuration,
    required this.firstResponseSampleCount,
  });
}

/// Complete operational team analytics snapshot.
///
/// NOTE: Does NOT represent financial ROI, actual collected revenue,
/// commission, or marketing ad-spend return.
class TeamAnalyticsSummary {
  final int totalCustomers;
  final int activeCustomers;
  final int archivedIncludedCount;
  final int closedDeals;
  final int lostCustomers;
  final int inProgressCustomers;

  /// Operational conversion ratio in `[0.0, 1.0]`, or `null` when [totalCustomers] is 0.
  final double? conversionRate;

  /// Sum of quoted `customer.price` for closed deals — NOT actual revenue or ROI.
  final double closedQuotedPriceTotal;

  /// Average `firstContactedAt - createdAt` computed solely from valid forward-only samples.
  final Duration? avgFirstResponseDuration;
  final int firstResponseSampleCount;
  final int firstResponseExcludedLegacyCount;
  final int firstResponseExcludedInvalidCount;

  final int closedWithExactTimestampCount;
  final int closedMissingTimestampCount;
  final int lostWithExactTimestampCount;
  final int lostMissingTimestampCount;

  final List<LeadSourceMetric> leadSourceStats;
  final List<LostReasonMetric> lostReasonStats;
  final List<SalespersonMetric> salesStats;

  final DateTime? rangeStart;
  final DateTime? rangeEnd;

  const TeamAnalyticsSummary({
    required this.totalCustomers,
    required this.activeCustomers,
    required this.archivedIncludedCount,
    required this.closedDeals,
    required this.lostCustomers,
    required this.inProgressCustomers,
    required this.conversionRate,
    required this.closedQuotedPriceTotal,
    required this.avgFirstResponseDuration,
    required this.firstResponseSampleCount,
    required this.firstResponseExcludedLegacyCount,
    this.firstResponseExcludedInvalidCount = 0,
    required this.closedWithExactTimestampCount,
    required this.closedMissingTimestampCount,
    required this.lostWithExactTimestampCount,
    required this.lostMissingTimestampCount,
    required this.leadSourceStats,
    required this.lostReasonStats,
    required this.salesStats,
    this.rangeStart,
    this.rangeEnd,
  });

  bool get isEmpty => totalCustomers == 0;
}
