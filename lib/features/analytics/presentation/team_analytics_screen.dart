import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/whatsapp_logo_icon.dart';
import '../../customers/domain/customer_model.dart';
import '../domain/team_analytics_models.dart';
import '../domain/team_analytics_service.dart';

/// Management-only operational analytics tab embedded in `AdminDashboard`.
///
/// Reuses the existing `adminCustomersProvider` stream passed in via
/// [customers] (zero extra Firestore reads). Does NOT claim financial ROI.
class TeamAnalyticsScreen extends StatefulWidget {
  final List<Customer> customers;
  final List<AnalyticsUserRef> salesUsers;
  final bool canAccess;
  final DateTime? referenceNow;

  const TeamAnalyticsScreen({
    super.key,
    required this.customers,
    required this.salesUsers,
    this.canAccess = true,
    this.referenceNow,
  });

  @override
  State<TeamAnalyticsScreen> createState() => _TeamAnalyticsScreenState();
}

class _TeamAnalyticsScreenState extends State<TeamAnalyticsScreen> {
  static const String _tagHistorical = 'تاريخي متاح';
  static const String _tagForwardOnly = 'يتطلب التتبع الجديد';
  static const String _disclaimerBannerText =
      'مؤشرات الأداء التشغيلي — لا تتوفر بيانات الإيرادات الفعلية أو تكاليف الإعلانات لحساب عائد استثمار مالي (ROI)';
  static const String _quotedPriceSubtitle =
      'إجمالي الأسعار المعروضة للصفقات المغلقة — ليس إيراداً فعلياً ولا ROI مالياً';

  static const Color _historicalColor = AppTheme.primaryColor;
  static const Color _forwardOnlyColor = Color(0xFFB45309);
  static const Color _totalBarColor = AppTheme.secondaryColor;
  static const Color _closedBarColor = Color(0xFF16A34A);

  final NumberFormat _currencyFormatter = NumberFormat('#,###');
  final DateFormat _dateFormatter = DateFormat('yyyy/MM/dd');

  TeamAnalyticsFilter _filter = const TeamAnalyticsFilter();

  Future<void> _pickCustomRange() async {
    final now = widget.referenceNow ?? DateTime.now();
    final initialRange = _filter.customRange ??
        DateTimeRange(
          start: DateTime(now.year, now.month, now.day - 29),
          end: DateTime(now.year, now.month, now.day),
        );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: initialRange,
      locale: const Locale('ar'),
      helpText: 'اختر فترة إنشاء العملاء',
      cancelText: 'إلغاء',
      confirmText: 'تطبيق',
    );

    if (picked == null || !mounted) return;
    setState(() {
      _filter = _filter.copyWith(
        dateRange: AnalyticsDateRange.custom,
        customRange: picked,
      );
    });
  }

  String _formatPercent(double? ratio) {
    if (ratio == null || !ratio.isFinite) return 'غير متاح';
    return '${(ratio * 100).toStringAsFixed(1)}%';
  }

  String _formatUserDropdownLabel(AnalyticsUserRef user) {
    final base = user.displayName.trim().isNotEmpty
        ? user.displayName.trim()
        : AppConstants.msgUnknownEmployee;
    if (user.isActive) return base;
    return base.contains('(معطل)') ? base : '$base (معطل)';
  }

  String _shortAxisLabel(String text, {int maxChars = 11}) {
    final trimmed = text.trim();
    if (trimmed.length <= maxChars) return trimmed;
    return '${trimmed.substring(0, maxChars - 1)}…';
  }

  double _chartInterval(double maxVal) {
    if (maxVal <= 5) return 1;
    if (maxVal <= 20) return 5;
    if (maxVal <= 50) return 10;
    if (maxVal <= 100) return 20;
    return (maxVal / 5).ceilToDouble();
  }

  double _niceMaxY(double rawMax) {
    if (rawMax <= 0) return 4;
    if (rawMax <= 4) return 4;
    final interval = _chartInterval(rawMax);
    return (rawMax / interval).ceil() * interval + (rawMax % interval == 0 ? 1 : 0);
  }

  Color _lostReasonColor(String key) {
    if (key == LostReasonMetric.unspecifiedKey) return Colors.blueGrey.shade400;
    return AppConstants.lostReasonColor(key);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.canAccess) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(
            child: Text(
              'هذه الصفحة متاحة لمسؤولي النظام النشطين فقط.',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          ),
        ),
      );
    }

    final usersById = <String, AnalyticsUserRef>{};
    for (final user in widget.salesUsers) {
      if (user.uid.trim().isEmpty) continue;
      usersById[user.uid.trim()] = user;
    }

    // Ensure any customer owner not present in salesUsers still resolves safely
    // (never exposing raw UIDs).
    final dropdownUsers = <AnalyticsUserRef>[...usersById.values];
    final selectedSalesId = _filter.salesId;
    if (selectedSalesId != null &&
        selectedSalesId.isNotEmpty &&
        selectedSalesId != 'all' &&
        !usersById.containsKey(selectedSalesId)) {
      dropdownUsers.add(
        AnalyticsUserRef(
          uid: selectedSalesId,
          displayName: AppConstants.msgUnknownEmployee,
          isActive: false,
        ),
      );
    }

    final summary = TeamAnalyticsService.compute(
      customers: widget.customers,
      filter: _filter,
      usersById: usersById,
      now: widget.referenceNow,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeaderCard(summary),
          const SizedBox(height: 16),
          _buildFiltersCard(dropdownUsers),
          const SizedBox(height: 16),
          if (summary.isEmpty) ...[
            _buildEmptyState(),
          ] else ...[
            _buildKpiGrid(summary),
            const SizedBox(height: 16),
            _buildLeadSourceSection(summary),
            const SizedBox(height: 16),
            _buildLostReasonsSection(summary),
            const SizedBox(height: 16),
            _buildSalesComparisonSection(summary),
            const SizedBox(height: 16),
            _buildTimestampCoverageCard(summary),
          ],
          const SizedBox(height: 16),
          _buildMethodologyTile(),
        ],
      ),
    );
  }

  Widget _buildHeaderCard(TeamAnalyticsSummary summary) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.analytics_outlined,
                        color: AppTheme.primaryColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تحليلات أداء الفريق (الأداء التشغيلي)',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'تُحسب المؤشرات من العملاء النشطين${_filter.includeArchived ? ' والمؤرشفين' : ''} حسب تاريخ الإنشاء (createdAt).',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildMetricTag(_tagHistorical, _historicalColor),
                    _buildMetricTag(_tagForwardOnly, _forwardOnlyColor),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Colors.amber.shade900,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _disclaimerBannerText,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.amber.shade900,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (summary.rangeStart != null && summary.rangeEnd != null) ...[
              const SizedBox(height: 8),
              Text(
                'النطاق الزمني لإنشاء العملاء: ${_dateFormatter.format(summary.rangeStart!)} — ${_dateFormatter.format(summary.rangeEnd!)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFiltersCard(List<AnalyticsUserRef> users) {
    final currentSalesValue =
        (_filter.salesId == null || _filter.salesId!.isEmpty)
            ? 'all'
            : _filter.salesId!;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'عوامل التصفية',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: AnalyticsDateRange.values.map((range) {
                final isSelected = _filter.dateRange == range;
                return ChoiceChip(
                  label: Text(range.label),
                  selected: isSelected,
                  selectedColor: AppTheme.primaryColor.withValues(alpha: 0.16),
                  labelStyle: TextStyle(
                    color: isSelected
                        ? AppTheme.primaryColor
                        : AppTheme.textPrimary,
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.w500,
                    fontSize: 13,
                  ),
                  side: BorderSide(
                    color: isSelected
                        ? AppTheme.primaryColor
                        : AppTheme.borderColor,
                  ),
                  onSelected: (_) {
                    if (range == AnalyticsDateRange.custom) {
                      _pickCustomRange();
                    } else {
                      setState(() {
                        _filter = _filter.copyWith(
                          dateRange: range,
                          clearCustomRange: true,
                        );
                      });
                    }
                  },
                );
              }).toList(),
            ),
            if (_filter.dateRange == AnalyticsDateRange.custom &&
                _filter.customRange != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'الفترة المختارة: ${_dateFormatter.format(_filter.customRange!.start)} - ${_dateFormatter.format(_filter.customRange!.end)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.primaryColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.date_range, size: 16),
                    label: const Text('تغيير الفترة'),
                    onPressed: _pickCustomRange,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 650;
                final salesDropdown = DropdownButtonFormField<String>(
                  key: const ValueKey('analytics_sales_filter'),
                  value: currentSalesValue,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'مسؤول المبيعات',
                    prefixIcon: Icon(Icons.badge_outlined, size: 20),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: 'all',
                      child: Text(
                        'كل الفريق',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ...users.map(
                      (u) => DropdownMenuItem(
                        value: u.uid,
                        child: Text(
                          _formatUserDropdownLabel(u),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      if (value == null || value == 'all') {
                        _filter = _filter.copyWith(clearSalesId: true);
                      } else {
                        _filter = _filter.copyWith(salesId: value);
                      }
                    });
                  },
                );

                final archiveSwitch = Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.backgroundColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Row(
                    mainAxisSize:
                        isWide ? MainAxisSize.min : MainAxisSize.max,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Flexible(
                        child: Text(
                          'تضمين المؤرشفين',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        key: const ValueKey('analytics_include_archived'),
                        value: _filter.includeArchived,
                        activeThumbColor: AppTheme.primaryColor,
                        onChanged: (value) {
                          setState(() {
                            _filter = _filter.copyWith(includeArchived: value);
                          });
                        },
                      ),
                    ],
                  ),
                );

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: salesDropdown),
                      const SizedBox(width: 12),
                      archiveSwitch,
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    salesDropdown,
                    const SizedBox(height: 10),
                    archiveSwitch,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bar_chart_outlined,
              size: 52,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            const Text(
              'لا توجد بيانات مطابقة للتصفية الحالية',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'جرّب تغيير الفترة الزمنية أو اختيار مسؤول مبيعات آخر أو تفعيل خيار تضمين المؤرشفين.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiGrid(TeamAnalyticsSummary summary) {
    final avgFirstResponseValue = summary.firstResponseSampleCount == 0 ||
            summary.avgFirstResponseDuration == null
        ? 'غير متاح بعد'
        : TeamAnalyticsService.formatDurationArabic(
            summary.avgFirstResponseDuration!,
          );

    final firstResponseSubtitle = summary.firstResponseSampleCount == 0
        ? 'العينة: 0 من ${summary.totalCustomers} عميل (لا توجد طوابع أول تواصل بعد)'
        : 'العينة: ${summary.firstResponseSampleCount} من ${summary.totalCustomers} عميل'
            '${summary.firstResponseExcludedLegacyCount > 0 ? ' • ${summary.firstResponseExcludedLegacyCount} بدون طابع تاريخي' : ''}'
            '${summary.firstResponseExcludedInvalidCount > 0 ? ' • ${summary.firstResponseExcludedInvalidCount} طابع مستبعد' : ''}';

    final cards = [
      _KpiCardData(
        title: 'إجمالي العملاء',
        value: summary.totalCustomers.toString(),
        subtitle: summary.archivedIncludedCount > 0
            ? 'نشط: ${summary.activeCustomers} • مؤرشف: ${summary.archivedIncludedCount}'
            : 'قيد المتابعة: ${summary.inProgressCustomers}',
        icon: Icons.people_alt_outlined,
        accentColor: AppTheme.primaryColor,
        tagLabel: _tagHistorical,
        tagColor: _historicalColor,
      ),
      _KpiCardData(
        title: 'الصفقات المغلقة',
        value: summary.closedDeals.toString(),
        subtitle: summary.closedDeals > 0
            ? 'بختم closedAt دقيق: ${summary.closedWithExactTimestampCount} من ${summary.closedDeals}'
            : 'لا توجد صفقات مغلقة في الفترة',
        icon: Icons.check_circle_outline,
        accentColor: _closedBarColor,
        tagLabel: _tagHistorical,
        tagColor: _historicalColor,
      ),
      _KpiCardData(
        title: 'العملاء المفقودون',
        value: summary.lostCustomers.toString(),
        subtitle: summary.lostCustomers > 0
            ? 'بختم lostAt دقيق: ${summary.lostWithExactTimestampCount} من ${summary.lostCustomers}'
            : 'لا يوجد عملاء مفقودون في الفترة',
        icon: Icons.cancel_outlined,
        accentColor: Colors.red.shade700,
        tagLabel: _tagHistorical,
        tagColor: _historicalColor,
      ),
      _KpiCardData(
        title: 'معدل التحويل (تشغيلي)',
        value: _formatPercent(summary.conversionRate),
        subtitle: 'المغلق ÷ إجمالي العملاء ضمن التصفية',
        icon: Icons.trending_up,
        accentColor: Colors.indigo,
        tagLabel: _tagHistorical,
        tagColor: _historicalColor,
      ),
      _KpiCardData(
        title: 'متوسط زمن أول تواصل',
        value: avgFirstResponseValue,
        subtitle: firstResponseSubtitle,
        icon: Icons.timer_outlined,
        accentColor: _forwardOnlyColor,
        tagLabel: _tagForwardOnly,
        tagColor: _forwardOnlyColor,
      ),
      _KpiCardData(
        title: 'الأسعار المعروضة للصفقات المغلقة',
        value:
            '${_currencyFormatter.format(summary.closedQuotedPriceTotal)} ${AppConstants.currency}',
        subtitle: _quotedPriceSubtitle,
        icon: Icons.payments_outlined,
        accentColor: Colors.teal.shade800,
        tagLabel: _tagHistorical,
        tagColor: _historicalColor,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width;
        if (constraints.maxWidth < 520) {
          width = constraints.maxWidth;
        } else if (constraints.maxWidth < 920) {
          width = (constraints.maxWidth - 12) / 2;
        } else {
          width = (constraints.maxWidth - 24) / 3;
        }

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards
              .map((data) => SizedBox(width: width, child: _buildKpiCard(data)))
              .toList(),
        );
      },
    );
  }

  Widget _buildKpiCard(_KpiCardData data) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: data.accentColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(data.icon, color: data.accentColor, size: 20),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _buildMetricTag(data.tagLabel, data.tagColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              data.title,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              data.value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              data.subtitle,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.textSecondary,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeadSourceSection(TeamAnalyticsSummary summary) {
    final stats = summary.leadSourceStats;
    final rawMax = stats.fold<int>(
      0,
      (prev, e) => math.max(prev, math.max(e.total, e.closed)),
    );
    final maxY = _niceMaxY(rawMax.toDouble());
    final interval = _chartInterval(maxY);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionHeader(
              title: 'أداء مصادر العملاء',
              icon: Icons.source_outlined,
              tagLabel: _tagHistorical,
              tagColor: _historicalColor,
            ),
            const SizedBox(height: 8),
            _buildChartLegend(const [
              ('إجمالي العملاء', _totalBarColor),
              ('صفقات مغلقة', _closedBarColor),
            ]),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final minChartWidth = math.max(
                  constraints.maxWidth,
                  stats.length * 84.0,
                );
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: minChartWidth,
                    height: 240,
                    child: BarChart(
                      BarChartData(
                        maxY: maxY,
                        alignment: BarChartAlignment.spaceAround,
                        barTouchData: BarTouchData(
                          enabled: true,
                          touchTooltipData: BarTouchTooltipData(
                            getTooltipColor: (_) => AppTheme.secondaryColor,
                            getTooltipItem: (group, groupIndex, rod, rodIndex) {
                              final item = stats[group.x.toInt()];
                              final metricLabel =
                                  rodIndex == 0 ? 'الإجمالي' : 'المغلق';
                              return BarTooltipItem(
                                '${item.label}\n$metricLabel: ${rod.toY.toInt()}',
                                const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              );
                            },
                          ),
                        ),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: interval,
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 34,
                              interval: interval,
                              getTitlesWidget: (value, meta) {
                                if (value < 0 || value % 1 != 0) {
                                  return const SizedBox.shrink();
                                }
                                return SideTitleWidget(
                                  meta: meta,
                                  child: Text(
                                    value.toInt().toString(),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 44,
                              getTitlesWidget: (value, meta) {
                                final idx = value.toInt();
                                if (idx < 0 || idx >= stats.length) {
                                  return const SizedBox.shrink();
                                }
                                return SideTitleWidget(
                                  meta: meta,
                                  space: 6,
                                  child: SizedBox(
                                    width: 72,
                                    child: Text(
                                      _shortAxisLabel(stats[idx].label),
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        barGroups: List.generate(stats.length, (i) {
                          final item = stats[i];
                          return BarChartGroupData(
                            x: i,
                            barsSpace: 4,
                            barRods: [
                              BarChartRodData(
                                toY: item.total.toDouble(),
                                color: _totalBarColor,
                                width: 12,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                              BarChartRodData(
                                toY: item.closed.toDouble(),
                                color: _closedBarColor,
                                width: 12,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 10),
            _buildLeadSourceBreakdown(stats),
          ],
        ),
      ),
    );
  }

  Widget _buildLeadSourceBreakdown(List<LeadSourceMetric> stats) {
    return Column(
      children: stats.map((item) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (item.key == AppConstants.leadSourceWhatsapp)
                    const WhatsappLogoIcon(size: 16)
                  else
                    Icon(
                      item.key == LeadSourceMetric.unspecifiedKey
                          ? Icons.help_outline
                          : AppConstants.leadSourceIcon(item.key),
                      size: 16,
                      color: item.key == LeadSourceMetric.unspecifiedKey
                          ? Colors.blueGrey
                          : AppConstants.leadSourceColor(item.key),
                    ),
                  const SizedBox(width: 6),
                  Text(
                    item.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  _buildMiniCount('الكل', item.total.toString(), _totalBarColor),
                  _buildMiniCount(
                    'مغلق',
                    item.closed.toString(),
                    _closedBarColor,
                  ),
                  _buildMiniCount(
                    'خسارة',
                    item.lost.toString(),
                    Colors.red.shade700,
                  ),
                  _buildMiniCount(
                    'تحويل',
                    _formatPercent(item.conversionRate),
                    Colors.indigo,
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLostReasonsSection(TeamAnalyticsSummary summary) {
    final stats = summary.lostReasonStats;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionHeader(
              title: 'أكثر أسباب الخسارة تكراراً',
              icon: Icons.pie_chart_outline,
              tagLabel: _tagHistorical,
              tagColor: _historicalColor,
            ),
            const SizedBox(height: 12),
            if (summary.lostCustomers == 0 || stats.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    'لا يوجد عملاء مفقودون ضمن التصفية الحالية.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final pieWidget = SizedBox(
                    height: 220,
                    child: PieChart(
                      PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 36,
                        sections: stats.map((item) {
                          final pct = (item.shareOfLost ?? 0) * 100;
                          return PieChartSectionData(
                            value: item.count.toDouble(),
                            color: _lostReasonColor(item.key),
                            radius: 54,
                            title: pct >= 8 ? '${pct.toStringAsFixed(0)}%' : '',
                            titleStyle: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  );

                  final rankedList = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: stats.map((item) {
                      final color = _lostReasonColor(item.key);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.label,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${item.count} (${_formatPercent(item.shareOfLost)})',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );

                  if (constraints.maxWidth >= 700) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(width: 240, child: pieWidget),
                        const SizedBox(width: 24),
                        Expanded(child: rankedList),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      pieWidget,
                      const SizedBox(height: 12),
                      rankedList,
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSalesComparisonSection(TeamAnalyticsSummary summary) {
    final stats = summary.salesStats;
    final rawMax = stats.fold<int>(
      0,
      (prev, e) => math.max(prev, math.max(e.total, e.closed)),
    );
    final maxY = _niceMaxY(rawMax.toDouble());
    final interval = _chartInterval(maxY);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionHeader(
              title: 'مقارنة أداء فريق المبيعات',
              icon: Icons.groups_outlined,
              tagLabel: _tagHistorical,
              tagColor: _historicalColor,
            ),
            const SizedBox(height: 4),
            const Text(
              'يُحتسب الأداء للمسؤول الحالي المسند إليه العميل (salesId الحالي عند إعادة التوزيع).',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 8),
            _buildChartLegend(const [
              ('إجمالي العملاء', _totalBarColor),
              ('صفقات مغلقة', _closedBarColor),
            ]),
            const SizedBox(height: 14),
            if (stats.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    'لا توجد بيانات مبيعات ضمن التصفية الحالية.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              )
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final minChartWidth = math.max(
                    constraints.maxWidth,
                    stats.length * 88.0,
                  );
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: minChartWidth,
                      height: 240,
                      child: BarChart(
                        BarChartData(
                          maxY: maxY,
                          alignment: BarChartAlignment.spaceAround,
                          barTouchData: BarTouchData(
                            enabled: true,
                            touchTooltipData: BarTouchTooltipData(
                              getTooltipColor: (_) => AppTheme.secondaryColor,
                              getTooltipItem:
                                  (group, groupIndex, rod, rodIndex) {
                                final item = stats[group.x.toInt()];
                                final label = item.isActive
                                    ? item.displayName
                                    : '${item.displayName} (معطل)';
                                final metricLabel =
                                    rodIndex == 0 ? 'الإجمالي' : 'المغلق';
                                return BarTooltipItem(
                                  '$label\n$metricLabel: ${rod.toY.toInt()}',
                                  const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                );
                              },
                            ),
                          ),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: interval,
                          ),
                          borderData: FlBorderData(show: false),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 34,
                                interval: interval,
                                getTitlesWidget: (value, meta) {
                                  if (value < 0 || value % 1 != 0) {
                                    return const SizedBox.shrink();
                                  }
                                  return SideTitleWidget(
                                    meta: meta,
                                    child: Text(
                                      value.toInt().toString(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 44,
                                getTitlesWidget: (value, meta) {
                                  final idx = value.toInt();
                                  if (idx < 0 || idx >= stats.length) {
                                    return const SizedBox.shrink();
                                  }
                                  final rep = stats[idx];
                                  final axisLabel = rep.isActive
                                      ? rep.displayName
                                      : '${rep.displayName} (معطل)';
                                  return SideTitleWidget(
                                    meta: meta,
                                    space: 6,
                                    child: SizedBox(
                                      width: 76,
                                      child: Text(
                                        _shortAxisLabel(
                                          axisLabel,
                                          maxChars: 12,
                                        ),
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: rep.isActive
                                              ? AppTheme.textPrimary
                                              : Colors.grey.shade600,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          barGroups: List.generate(stats.length, (i) {
                            final item = stats[i];
                            return BarChartGroupData(
                              x: i,
                              barsSpace: 4,
                              barRods: [
                                BarChartRodData(
                                  toY: item.total.toDouble(),
                                  color: _totalBarColor,
                                  width: 12,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4),
                                  ),
                                ),
                                BarChartRodData(
                                  toY: item.closed.toDouble(),
                                  color: _closedBarColor,
                                  width: 12,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4),
                                  ),
                                ),
                              ],
                            );
                          }),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 800) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowColor: WidgetStateProperty.all(
                          AppTheme.backgroundColor,
                        ),
                        columnSpacing: 20,
                        columns: const [
                          DataColumn(label: Text('الموظف')),
                          DataColumn(label: Text('الإجمالي'), numeric: true),
                          DataColumn(label: Text('مغلق'), numeric: true),
                          DataColumn(label: Text('خسارة'), numeric: true),
                          DataColumn(label: Text('قيد المتابعة'), numeric: true),
                          DataColumn(label: Text('معدل التحويل')),
                          DataColumn(label: Text('أسعار معروضة (مغلقة)')),
                          DataColumn(label: Text('متوسط أول تواصل')),
                        ],
                        rows: stats.map((rep) {
                          final responseText =
                              rep.firstResponseSampleCount == 0 ||
                                      rep.avgFirstResponseDuration == null
                                  ? 'غير متاح بعد'
                                  : '${TeamAnalyticsService.formatDurationArabic(rep.avgFirstResponseDuration!)} (${rep.firstResponseSampleCount}/${rep.total})';
                          return DataRow(
                            cells: [
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      rep.displayName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (!rep.isActive) ...[
                                      const SizedBox(width: 6),
                                      _buildInactiveBadge(),
                                    ],
                                  ],
                                ),
                              ),
                              DataCell(Text(rep.total.toString())),
                              DataCell(Text(rep.closed.toString())),
                              DataCell(Text(rep.lost.toString())),
                              DataCell(Text(rep.active.toString())),
                              DataCell(Text(_formatPercent(rep.conversionRate))),
                              DataCell(
                                Text(
                                  '${_currencyFormatter.format(rep.closedQuotedPriceTotal)} ${AppConstants.currency}',
                                ),
                              ),
                              DataCell(Text(responseText)),
                            ],
                          );
                        }).toList(),
                      ),
                    );
                  }

                  return Column(
                    children: stats.map((rep) {
                      final responseText = rep.firstResponseSampleCount == 0 ||
                              rep.avgFirstResponseDuration == null
                          ? 'غير متاح بعد (0/${rep.total})'
                          : '${TeamAnalyticsService.formatDurationArabic(rep.avgFirstResponseDuration!)} (${rep.firstResponseSampleCount}/${rep.total})';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.backgroundColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  rep.displayName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                if (!rep.isActive) _buildInactiveBadge(),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              children: [
                                _buildMiniCount(
                                  'الإجمالي',
                                  rep.total.toString(),
                                  _totalBarColor,
                                ),
                                _buildMiniCount(
                                  'مغلق',
                                  rep.closed.toString(),
                                  _closedBarColor,
                                ),
                                _buildMiniCount(
                                  'خسارة',
                                  rep.lost.toString(),
                                  Colors.red.shade700,
                                ),
                                _buildMiniCount(
                                  'قيد المتابعة',
                                  rep.active.toString(),
                                  Colors.blue.shade700,
                                ),
                                _buildMiniCount(
                                  'تحويل',
                                  _formatPercent(rep.conversionRate),
                                  Colors.indigo,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'الأسعار المعروضة للصفقات المغلقة (ليس إيراداً): ${_currencyFormatter.format(rep.closedQuotedPriceTotal)} ${AppConstants.currency}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'متوسط أول تواصل ($_tagForwardOnly): $responseText',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _forwardOnlyColor,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTimestampCoverageCard(TeamAnalyticsSummary summary) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionHeader(
              title: 'تغطية الطوابع الزمنية الجديدة',
              icon: Icons.schedule_outlined,
              tagLabel: _tagForwardOnly,
              tagColor: _forwardOnlyColor,
            ),
            const SizedBox(height: 8),
            const Text(
              'لا يتم تقدير أو تعبئة أي طوابع زمنية بأثر رجعي للعملاء القدامى. الأرقام التالية توضّح حجم العينة المتاحة فعلياً:',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _buildCoveragePill(
                  label: 'أول تواصل (firstContactedAt)',
                  value:
                      '${summary.firstResponseSampleCount} / ${summary.totalCustomers}',
                  detail:
                      'بدون طابع: ${summary.firstResponseExcludedLegacyCount}'
                      '${summary.firstResponseExcludedInvalidCount > 0 ? ' • مستبعد: ${summary.firstResponseExcludedInvalidCount}' : ''}',
                ),
                _buildCoveragePill(
                  label: 'تاريخ الإغلاق (closedAt)',
                  value:
                      '${summary.closedWithExactTimestampCount} / ${summary.closedDeals}',
                  detail:
                      'عملاء قدامى بدون طابع: ${summary.closedMissingTimestampCount}',
                ),
                _buildCoveragePill(
                  label: 'تاريخ الخسارة (lostAt)',
                  value:
                      '${summary.lostWithExactTimestampCount} / ${summary.lostCustomers}',
                  detail:
                      'عملاء قدامى بدون طابع: ${summary.lostMissingTimestampCount}',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoveragePill({
    required String label,
    required String value,
    required String detail,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: _forwardOnlyColor,
            ),
          ),
          Text(
            detail,
            style: const TextStyle(
              fontSize: 11,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMethodologyTile() {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const ValueKey('analytics_methodology_tile'),
        leading: const Icon(
          Icons.menu_book_outlined,
          color: AppTheme.primaryColor,
        ),
        title: const Text(
          'طريقة حساب المؤشرات وحدود البيانات',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: AppTheme.textPrimary,
          ),
        ),
        childrenPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          _MethodologyItem(
            title: '1) نطاق التصفية الزمنية (Cohort)',
            body:
                'تتم تصفية جميع العملاء وفق تاريخ الإنشاء (createdAt) داخل الفترة المحددة، وباستثناء المؤرشفين افتراضياً ما لم يتم تفعيل خيار "تضمين المؤرشفين".',
          ),
          _MethodologyItem(
            title: '2) معدل التحويل التشغيلي',
            body:
                'معدل التحويل = (عدد الصفقات المغلقة closed ÷ إجمالي العملاء ضمن التصفية) × 100. عند وجود 0 عملاء تظهر القيمة غير متاحة ولا يُعرض 0% مضلل.',
          ),
          _MethodologyItem(
            title: '3) الأسعار المعروضة للصفقات المغلقة (ليس ROI مالياً)',
            body:
                'إجمالي الأسعار المعروضة = مجموع الحقل customer.price للعملاء بحالة closed فقط. هذا الرقم يعكس الأسعار المعروضة فقط وليس إيراداً فعلياً ولا عمولة ولا عائد استثمار مالي (ROI)، نظراً لعدم وجود بيانات التحصيل الفعلي أو تكاليف الإعلانات.',
          ),
          _MethodologyItem(
            title: '4) أداء مصادر العملاء',
            body:
                'يُجمع العملاء حسب الحقل leadSource (الإجمالي، المغلق، الخسارة، معدل التحويل = المغلق ÷ إجمالي المصدر). العملاء القدامى الذين لا يملكون مصدراً يظهرون في فئة "غير محدد".',
          ),
          _MethodologyItem(
            title: '5) أكثر أسباب الخسارة تكراراً',
            body:
                'يُجمع العملاء بحالة lost حسب lostReason، والنسبة = (عدد حالات السبب ÷ إجمالي المفقودين) × 100. الحالات التي لا تحمل سبباً تظهر في فئة "غير محدد".',
          ),
          _MethodologyItem(
            title: '6) متوسط زمن أول تواصل (يتطلب التتبع الجديد)',
            body:
                'المتوسط = متوسط (firstContactedAt − createdAt) فقط للعملاء الذين يملكون طابع firstContactedAt صحيحاً (≥ createdAt). يُسجَّل الطابع تلقائياً مرة واحدة فقط عند أول انتقال من fresh إلى حالة تواصل أو عند تسجيل تواصل مؤكد لعميل بحالة fresh (call / whatsapp / site_visit / meeting)، ولا يُسجَّل عند الملاحظات أو محاولات الاتصال غير المؤكدة أو للعملاء القدامى الذين تجاوزوا حالة fresh.',
          ),
          _MethodologyItem(
            title: '7) الطوابع الزمنية الجديدة (تتبع للأمام فقط)',
            body:
                'الطوابع firstContactedAt و closedAt و lostAt مفعّلة للأمام فقط ولا يتم تعبئتها أو تقديرها للعملاء القدامى. لذلك تُعرض أعداد التغطية الدقيقة بجانب المؤشرات المعتمدة عليها.',
          ),
          _MethodologyItem(
            title: '8) إسناد الأداء للمسؤول الحالي',
            body:
                'العملاء المعاد توزيعهم يُحتسبون ضمن أداء المسؤول الحالي المسند إليه العميل (salesId الحالي). كما يظهر الموظفون المعطلون بوضوح مع وسم "(معطل)" إذا بقيت لديهم سجلات.',
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required IconData icon,
    required String tagLabel,
    required Color tagColor,
  }) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: AppTheme.primaryColor),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
        _buildMetricTag(tagLabel, tagColor),
      ],
    );
  }

  Widget _buildMetricTag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildInactiveBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '(معطل)',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Colors.grey.shade700,
        ),
      ),
    );
  }

  Widget _buildChartLegend(List<(String, Color)> entries) {
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: entries.map((e) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: e.$2,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              e.$1,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
      }).toList(),
    );
  }

  Widget _buildMiniCount(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _KpiCardData {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final String tagLabel;
  final Color tagColor;

  const _KpiCardData({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.tagLabel,
    required this.tagColor,
  });
}

class _MethodologyItem extends StatelessWidget {
  final String title;
  final String body;

  const _MethodologyItem({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            body,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
