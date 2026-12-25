import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';
import '../../customers/domain/customer_model.dart';
import 'team_analytics_models.dart';

/// Pure-Dart operational analytics calculator (zero Firebase dependency).
///
/// Computes cohort-based operational metrics from an already-loaded list of
/// [Customer] records, reusing the existing `adminCustomersProvider` stream
/// without extra Firestore reads.
class TeamAnalyticsService {
  const TeamAnalyticsService._();

  /// Resolves the inclusive local `[start, end]` cohort window on `createdAt`.
  static ({DateTime? start, DateTime? end}) resolveDateWindow({
    required AnalyticsDateRange dateRange,
    required DateTime now,
    DateTimeRange? customRange,
  }) {
    final localNow = now.toLocal();
    final todayStart = DateTime(localNow.year, localNow.month, localNow.day);
    final todayEnd = DateTime(
      localNow.year,
      localNow.month,
      localNow.day,
      23,
      59,
      59,
      999,
      999,
    );

    switch (dateRange) {
      case AnalyticsDateRange.all:
        return (start: null, end: null);
      case AnalyticsDateRange.last7Days:
        return (
          start: DateTime(todayStart.year, todayStart.month, todayStart.day - 6),
          end: todayEnd,
        );
      case AnalyticsDateRange.last30Days:
        return (
          start:
              DateTime(todayStart.year, todayStart.month, todayStart.day - 29),
          end: todayEnd,
        );
      case AnalyticsDateRange.last90Days:
        return (
          start:
              DateTime(todayStart.year, todayStart.month, todayStart.day - 89),
          end: todayEnd,
        );
      case AnalyticsDateRange.custom:
        if (customRange == null) {
          return (start: null, end: null);
        }
        final rawStart = customRange.start.toLocal();
        final rawEnd = customRange.end.toLocal();
        final startDay = DateTime(rawStart.year, rawStart.month, rawStart.day);
        final endDay = DateTime(rawEnd.year, rawEnd.month, rawEnd.day);
        final orderedStart = startDay.isAfter(endDay) ? endDay : startDay;
        final orderedEnd = startDay.isAfter(endDay) ? startDay : endDay;
        return (
          start: orderedStart,
          end: DateTime(
            orderedEnd.year,
            orderedEnd.month,
            orderedEnd.day,
            23,
            59,
            59,
            999,
            999,
          ),
        );
    }
  }

  static TeamAnalyticsSummary compute({
    required List<Customer> customers,
    required TeamAnalyticsFilter filter,
    required Map<String, AnalyticsUserRef> usersById,
    DateTime? now,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final window = resolveDateWindow(
      dateRange: filter.dateRange,
      now: effectiveNow,
      customRange: filter.customRange,
    );

    final salesFilter = filter.salesId?.trim();
    final hasSalesFilter =
        salesFilter != null && salesFilter.isNotEmpty && salesFilter != 'all';

    // 1. Cohort filtering (by createdAt, archive flag, and current salesId)
    final filtered = <Customer>[];
    for (final c in customers) {
      if (!filter.includeArchived && c.isArchived) continue;
      if (hasSalesFilter && c.salesId != salesFilter) continue;

      final createdLocal = c.createdAt.toLocal();
      if (window.start != null && createdLocal.isBefore(window.start!)) {
        continue;
      }
      if (window.end != null && createdLocal.isAfter(window.end!)) {
        continue;
      }
      filtered.add(c);
    }

    if (filtered.isEmpty) {
      return TeamAnalyticsSummary(
        totalCustomers: 0,
        activeCustomers: 0,
        archivedIncludedCount: 0,
        closedDeals: 0,
        lostCustomers: 0,
        inProgressCustomers: 0,
        conversionRate: null,
        closedQuotedPriceTotal: 0,
        avgFirstResponseDuration: null,
        firstResponseSampleCount: 0,
        firstResponseExcludedLegacyCount: 0,
        firstResponseExcludedInvalidCount: 0,
        closedWithExactTimestampCount: 0,
        closedMissingTimestampCount: 0,
        lostWithExactTimestampCount: 0,
        lostMissingTimestampCount: 0,
        leadSourceStats: const [],
        lostReasonStats: const [],
        salesStats: const [],
        rangeStart: window.start,
        rangeEnd: window.end,
      );
    }

    // 2. Single-pass aggregation
    var activeCustomers = 0;
    var archivedIncludedCount = 0;
    var closedDeals = 0;
    var lostCustomers = 0;
    var closedQuotedPriceTotal = 0.0;

    var firstResponseMicrosSum = 0;
    var firstResponseSampleCount = 0;
    var firstResponseExcludedLegacyCount = 0;
    var firstResponseExcludedInvalidCount = 0;

    var closedWithExactTimestampCount = 0;
    var closedMissingTimestampCount = 0;
    var lostWithExactTimestampCount = 0;
    var lostMissingTimestampCount = 0;

    final sourceAcc = <String, _SourceAcc>{};
    final lostReasonAcc = <String, int>{};
    final salesAcc = <String, _SalesAcc>{};

    for (final c in filtered) {
      if (c.isArchived) {
        archivedIncludedCount++;
      } else {
        activeCustomers++;
      }

      final isClosed = c.status == AppConstants.statusClosed;
      final isLost = c.status == AppConstants.statusLost;
      final validPrice = (c.price.isFinite && c.price >= 0) ? c.price : 0.0;

      if (isClosed) {
        closedDeals++;
        closedQuotedPriceTotal += validPrice;
        if (c.closedAt != null) {
          closedWithExactTimestampCount++;
        } else {
          closedMissingTimestampCount++;
        }
      } else if (isLost) {
        lostCustomers++;
        if (c.lostAt != null) {
          lostWithExactTimestampCount++;
        } else {
          lostMissingTimestampCount++;
        }

        final reasonKey = (c.lostReason != null &&
                AppConstants.allLostReasons.contains(c.lostReason))
            ? c.lostReason!
            : LostReasonMetric.unspecifiedKey;
        lostReasonAcc[reasonKey] = (lostReasonAcc[reasonKey] ?? 0) + 1;
      }

      // Forward-only first-response time (strictly non-null & >= createdAt)
      int? validResponseMicros;
      final firstContact = c.firstContactedAt;
      if (firstContact == null) {
        firstResponseExcludedLegacyCount++;
      } else if (firstContact.isBefore(c.createdAt)) {
        firstResponseExcludedInvalidCount++;
      } else {
        validResponseMicros = firstContact.difference(c.createdAt).inMicroseconds;
        firstResponseMicrosSum += validResponseMicros;
        firstResponseSampleCount++;
      }

      // Lead source aggregation (explicit 'unspecified' bucket for legacy docs)
      final sourceKey = (c.leadSource != null &&
              AppConstants.allLeadSources.contains(c.leadSource))
          ? c.leadSource!
          : LeadSourceMetric.unspecifiedKey;
      final sAcc = sourceAcc.putIfAbsent(sourceKey, _SourceAcc.new);
      sAcc.total++;
      if (isClosed) sAcc.closed++;
      if (isLost) sAcc.lost++;

      // Salesperson aggregation attributed to current salesId
      final repKey = c.salesId.trim();
      final repAcc = salesAcc.putIfAbsent(repKey, _SalesAcc.new);
      repAcc.total++;
      if (isClosed) {
        repAcc.closed++;
        repAcc.closedQuotedPriceTotal += validPrice;
      } else if (isLost) {
        repAcc.lost++;
      } else {
        repAcc.active++;
      }
      if (validResponseMicros != null) {
        repAcc.firstResponseMicrosSum += validResponseMicros;
        repAcc.firstResponseSampleCount++;
      }
    }

    final totalCustomers = filtered.length;
    final inProgressCustomers = totalCustomers - closedDeals - lostCustomers;

    final leadSourceStats = sourceAcc.entries.map((e) {
      final isUnspecified = e.key == LeadSourceMetric.unspecifiedKey;
      final label = isUnspecified
          ? LeadSourceMetric.unspecifiedLabel
          : AppConstants.leadSourceLabel(e.key);
      return LeadSourceMetric(
        key: e.key,
        label: label,
        total: e.value.total,
        closed: e.value.closed,
        lost: e.value.lost,
        conversionRate:
            e.value.total == 0 ? null : e.value.closed / e.value.total,
      );
    }).toList()
      ..sort((a, b) {
        final byTotal = b.total.compareTo(a.total);
        if (byTotal != 0) return byTotal;
        final byClosed = b.closed.compareTo(a.closed);
        if (byClosed != 0) return byClosed;
        return a.label.compareTo(b.label);
      });

    final lostReasonStats = lostReasonAcc.entries.map((e) {
      final isUnspecified = e.key == LostReasonMetric.unspecifiedKey;
      final label = isUnspecified
          ? LostReasonMetric.unspecifiedLabel
          : AppConstants.lostReasonLabel(e.key);
      return LostReasonMetric(
        key: e.key,
        label: label,
        count: e.value,
        shareOfLost: lostCustomers == 0 ? null : e.value / lostCustomers,
      );
    }).toList()
      ..sort((a, b) {
        final byCount = b.count.compareTo(a.count);
        if (byCount != 0) return byCount;
        return a.label.compareTo(b.label);
      });

    final salesStats = salesAcc.entries.map((e) {
      final user = usersById[e.key];
      final rawName = user?.displayName.trim() ?? '';
      final displayName =
          rawName.isNotEmpty ? rawName : AppConstants.msgUnknownEmployee;
      final isActive = user?.isActive ?? false;
      final acc = e.value;
      final avgResponse = acc.firstResponseSampleCount == 0
          ? null
          : Duration(
              microseconds:
                  (acc.firstResponseMicrosSum / acc.firstResponseSampleCount)
                      .round(),
            );
      return SalespersonMetric(
        salesId: e.key,
        displayName: displayName,
        isActive: isActive,
        total: acc.total,
        closed: acc.closed,
        lost: acc.lost,
        active: acc.active,
        conversionRate: acc.total == 0 ? null : acc.closed / acc.total,
        closedQuotedPriceTotal: acc.closedQuotedPriceTotal,
        avgFirstResponseDuration: avgResponse,
        firstResponseSampleCount: acc.firstResponseSampleCount,
      );
    }).toList()
      ..sort((a, b) {
        final byClosed = b.closed.compareTo(a.closed);
        if (byClosed != 0) return byClosed;
        final byTotal = b.total.compareTo(a.total);
        if (byTotal != 0) return byTotal;
        return a.displayName.compareTo(b.displayName);
      });

    final avgFirstResponseDuration = firstResponseSampleCount == 0
        ? null
        : Duration(
            microseconds:
                (firstResponseMicrosSum / firstResponseSampleCount).round(),
          );

    return TeamAnalyticsSummary(
      totalCustomers: totalCustomers,
      activeCustomers: activeCustomers,
      archivedIncludedCount: archivedIncludedCount,
      closedDeals: closedDeals,
      lostCustomers: lostCustomers,
      inProgressCustomers: inProgressCustomers,
      conversionRate: totalCustomers == 0 ? null : closedDeals / totalCustomers,
      closedQuotedPriceTotal: closedQuotedPriceTotal,
      avgFirstResponseDuration: avgFirstResponseDuration,
      firstResponseSampleCount: firstResponseSampleCount,
      firstResponseExcludedLegacyCount: firstResponseExcludedLegacyCount,
      firstResponseExcludedInvalidCount: firstResponseExcludedInvalidCount,
      closedWithExactTimestampCount: closedWithExactTimestampCount,
      closedMissingTimestampCount: closedMissingTimestampCount,
      lostWithExactTimestampCount: lostWithExactTimestampCount,
      lostMissingTimestampCount: lostMissingTimestampCount,
      leadSourceStats: leadSourceStats,
      lostReasonStats: lostReasonStats,
      salesStats: salesStats,
      rangeStart: window.start,
      rangeEnd: window.end,
    );
  }

  /// Formats a duration into concise, human-readable Arabic text.
  static String formatDurationArabic(Duration duration) {
    final totalMinutes = duration.inMinutes;
    if (totalMinutes < 1) return 'أقل من دقيقة';
    if (totalMinutes < 60) return '$totalMinutes د';

    final totalHours = duration.inHours;
    final remMinutes = totalMinutes % 60;
    if (totalHours < 24) {
      return remMinutes == 0 ? '$totalHours س' : '$totalHours س $remMinutes د';
    }

    final days = duration.inDays;
    final remHours = totalHours % 24;
    return remHours == 0 ? '$days يوم' : '$days يوم $remHours س';
  }
}

class _SourceAcc {
  int total = 0;
  int closed = 0;
  int lost = 0;
}

class _SalesAcc {
  int total = 0;
  int closed = 0;
  int lost = 0;
  int active = 0;
  double closedQuotedPriceTotal = 0;
  int firstResponseMicrosSum = 0;
  int firstResponseSampleCount = 0;
}
