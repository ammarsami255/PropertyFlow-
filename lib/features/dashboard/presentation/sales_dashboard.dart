import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/login_screen.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/domain/customer_model.dart';
import '../../customers/presentation/add_customer_dialog.dart';
import '../../customers/presentation/customer_details_screen.dart';
import '../../customers/presentation/widgets/customer_contact_actions.dart';
import '../../profile/presentation/profile_screen.dart';

class SalesDashboard extends ConsumerStatefulWidget {
  const SalesDashboard({super.key});

  @override
  ConsumerState<SalesDashboard> createState() => _SalesDashboardState();
}

class _SalesDashboardState extends ConsumerState<SalesDashboard> {
  static const List<String> _followUpFilterOptions = [
    'all',
    'overdue',
    'today',
    'upcoming',
    'none',
  ];

  final _searchController = TextEditingController();
  String _selectedStatusFilter = 'all';
  String _selectedLeadSourceFilter = 'all';
  String _selectedFollowUpFilter = 'all';

  // [SEC-17]: One-shot guard preventing duplicate sign-out triggers across rebuilds
  bool _isSigningOutDisabled = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesFollowUpFilter(Customer c, String filter, DateTime now) {
    switch (filter) {
      case 'overdue':
        return c.isFollowUpOverdueAt(now);
      case 'today':
        return c.isFollowUpDueTodayAt(now);
      case 'upcoming':
        return c.isFollowUpUpcomingAt(now);
      case 'none':
        return !c.hasFollowUp;
      default:
        return true;
    }
  }

  String _followUpFilterLabel(String filter) {
    switch (filter) {
      case 'overdue':
        return 'متأخرة';
      case 'today':
        return 'اليوم';
      case 'upcoming':
        return 'قادمة';
      case 'none':
        return 'بدون متابعة';
      default:
        return 'كل المتابعات';
    }
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _selectedStatusFilter = 'all';
      _selectedLeadSourceFilter = 'all';
      _selectedFollowUpFilter = 'all';
    });
  }

  void _openProfile() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تسجيل الخروج'),
          content: const Text('هل أنت متأكد من رغبتك في تسجيل الخروج؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('خروج'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      await ref.read(authRepositoryProvider).signOut();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Watch current user profile to react immediately if disabled
    final userAsync = ref.watch(currentUserProfileProvider);

    userAsync.whenData((user) {
      if (user != null && !user.isActive && !_isSigningOutDisabled) {
        _isSigningOutDisabled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final messenger = ScaffoldMessenger.of(context);
          final navigator = Navigator.of(context);
          await ref.read(authRepositoryProvider).signOut();
          if (!mounted) return;
          messenger.showSnackBar(
            const SnackBar(
              content: Text(AppConstants.msgAccountDisabled),
              backgroundColor: Colors.red,
            ),
          );
          navigator.pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const LoginScreen()),
            (route) => false,
          );
        });
      }
    });

    final currentUser = userAsync.valueOrNull;
    final customersAsync = ref.watch(salesCustomersProvider);
    final now = DateTime.now();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(Icons.business_center, color: AppTheme.primaryColor),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'لوحة تحكم المبيعات',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (currentUser != null && !context.isMobile) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _openProfile,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryLight.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        currentUser.name.trim().isNotEmpty
                            ? currentUser.name.trim()
                            : currentUser.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            if (context.isMobile)
              IconButton(
                icon: const Icon(Icons.account_circle_outlined),
                tooltip: 'حسابي',
                onPressed: _openProfile,
              )
            else
              TextButton.icon(
                icon: const Icon(Icons.account_circle_outlined, size: 20),
                label: const Text('حسابي'),
                onPressed: _openProfile,
              ),
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'تسجيل الخروج',
              onPressed: _logout,
            ),
          ],
        ),
        body: customersAsync.when(
          data: (customers) {
            final total = customers.length;
            final fresh =
                customers.where((c) => c.status == AppConstants.statusFresh).length;
            final followUp =
                customers.where((c) => c.status == AppConstants.statusFollowUp).length;
            final closed =
                customers.where((c) => c.status == AppConstants.statusClosed).length;
            final overdueFollowUps =
                customers.where((c) => c.isFollowUpOverdueAt(now)).length;
            final todayFollowUps =
                customers.where((c) => c.isFollowUpDueTodayAt(now)).length;

            // [SEC-16]: Guard dropdown values against membership
            final effectiveStatusFilter = _selectedStatusFilter == 'all' ||
                    AppConstants.allStatuses.contains(_selectedStatusFilter)
                ? _selectedStatusFilter
                : 'all';
            final effectiveLeadSourceFilter = _selectedLeadSourceFilter == 'all' ||
                    AppConstants.allLeadSources.contains(_selectedLeadSourceFilter)
                ? _selectedLeadSourceFilter
                : 'all';
            final effectiveFollowUpFilter =
                _followUpFilterOptions.contains(_selectedFollowUpFilter)
                    ? _selectedFollowUpFilter
                    : 'all';

            // Apply search & filters
            final query = _searchController.text.trim().toLowerCase();
            final filtered = customers.where((c) {
              final matchesStatus = effectiveStatusFilter == 'all' ||
                  c.status == effectiveStatusFilter;
              final matchesLeadSource = effectiveLeadSourceFilter == 'all' ||
                  c.leadSource == effectiveLeadSourceFilter;
              final matchesFollowUp =
                  _matchesFollowUpFilter(c, effectiveFollowUpFilter, now);
              final matchesSearch = query.isEmpty ||
                  c.name.toLowerCase().contains(query) ||
                  c.phone.contains(query) ||
                  (c.projectName?.toLowerCase().contains(query) ?? false);
              return matchesStatus &&
                  matchesLeadSource &&
                  matchesFollowUp &&
                  matchesSearch;
            }).toList();

            final hasActiveFilters = query.isNotEmpty ||
                effectiveStatusFilter != 'all' ||
                effectiveLeadSourceFilter != 'all' ||
                effectiveFollowUpFilter != 'all';

            return SingleChildScrollView(
              padding: context.screenPadding,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top Statistics Row
                      _buildStatsRow(
                        total: total,
                        fresh: fresh,
                        followUp: followUp,
                        closed: closed,
                      ),
                      const SizedBox(height: 12),

                      // Follow-up Summary Badges
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          _buildFollowUpSummaryChip(
                            label: 'متابعات متأخرة',
                            count: overdueFollowUps,
                            color: Colors.red.shade700,
                            icon: Icons.warning_amber_rounded,
                            isActive: effectiveFollowUpFilter == 'overdue',
                            onTap: () {
                              setState(() {
                                _selectedFollowUpFilter =
                                    effectiveFollowUpFilter == 'overdue'
                                        ? 'all'
                                        : 'overdue';
                              });
                            },
                          ),
                          _buildFollowUpSummaryChip(
                            label: 'متابعات اليوم',
                            count: todayFollowUps,
                            color: Colors.orange.shade800,
                            icon: Icons.today_outlined,
                            isActive: effectiveFollowUpFilter == 'today',
                            onTap: () {
                              setState(() {
                                _selectedFollowUpFilter =
                                    effectiveFollowUpFilter == 'today'
                                        ? 'all'
                                        : 'today';
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Header & Add Customer Button
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          Text(
                            'عملائي (${filtered.length})',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.person_add, size: 18),
                            label: const Text('إضافة عميل'),
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (_) => const AddCustomerDialog(),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Filter Bar
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final isCompact = constraints.maxWidth < 650;
                              final double fullWidth = constraints.maxWidth;
                              final double halfWidth = (constraints.maxWidth - 12) / 2;
                              final double dropdownWidth = isCompact
                                  ? (fullWidth < 450 ? fullWidth : halfWidth)
                                  : 180;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 12,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      // Search Field
                                      SizedBox(
                                        width: isCompact ? fullWidth : 280,
                                        child: TextField(
                                          controller: _searchController,
                                          decoration: InputDecoration(
                                            hintText: 'بحث بالاسم، رقم الهاتف، أو المشروع...',
                                            prefixIcon: const Icon(Icons.search, size: 20),
                                            suffixIcon: _searchController.text.isNotEmpty
                                                ? IconButton(
                                                    icon: const Icon(Icons.clear, size: 18),
                                                    onPressed: () {
                                                      _searchController.clear();
                                                      setState(() {});
                                                    },
                                                  )
                                                : null,
                                          ),
                                          onChanged: (_) => setState(() {}),
                                        ),
                                      ),

                                      // Status Filter Dropdown
                                      SizedBox(
                                        width: dropdownWidth,
                                        child: DropdownButtonFormField<String>(
                                          value: effectiveStatusFilter,
                                          isExpanded: true,
                                          decoration: const InputDecoration(
                                            labelText: 'الحالة',
                                            prefixIcon: Icon(Icons.filter_list, size: 20),
                                          ),
                                          items: [
                                            const DropdownMenuItem(
                                              value: 'all',
                                              child: Text('جميع الحالات'),
                                            ),
                                            ...AppConstants.allStatuses.map(
                                              (st) => DropdownMenuItem(
                                                value: st,
                                                child: Text(
                                                  AppConstants.statusLabel(st),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ),
                                          ],
                                          onChanged: (val) {
                                            if (val != null) {
                                              setState(() => _selectedStatusFilter = val);
                                            }
                                          },
                                        ),
                                      ),

                                      // Lead Source Filter Dropdown
                                      SizedBox(
                                        width: dropdownWidth,
                                        child: DropdownButtonFormField<String>(
                                          value: effectiveLeadSourceFilter,
                                          isExpanded: true,
                                          decoration: const InputDecoration(
                                            labelText: 'المصدر',
                                          ),
                                          items: [
                                            const DropdownMenuItem(
                                              value: 'all',
                                              child: Text('جميع المصادر'),
                                            ),
                                            ...AppConstants.allLeadSources.map(
                                              (src) => DropdownMenuItem(
                                                value: src,
                                                child: Text(
                                                  AppConstants.leadSourceLabel(src),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ),
                                          ],
                                          onChanged: (val) {
                                            if (val != null) {
                                              setState(() => _selectedLeadSourceFilter = val);
                                            }
                                          },
                                        ),
                                      ),

                                      // Follow-up State Filter Dropdown
                                      SizedBox(
                                        width: dropdownWidth,
                                        child: DropdownButtonFormField<String>(
                                          value: effectiveFollowUpFilter,
                                          isExpanded: true,
                                          decoration: const InputDecoration(
                                            labelText: 'المتابعة',
                                          ),
                                          items: _followUpFilterOptions
                                              .map(
                                                (opt) => DropdownMenuItem(
                                                  value: opt,
                                                  child: Text(
                                                    _followUpFilterLabel(opt),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              )
                                              .toList(),
                                          onChanged: (val) {
                                            if (val != null) {
                                              setState(() => _selectedFollowUpFilter = val);
                                            }
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (hasActiveFilters) ...[
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: TextButton.icon(
                                        icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                                        label: const Text('مسح الفلاتر'),
                                        onPressed: _clearFilters,
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Customers List
                      if (filtered.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(48),
                            child: Column(
                              children: [
                                Icon(Icons.folder_open_outlined, size: 48, color: Colors.grey.shade400),
                                const SizedBox(height: 12),
                                Text(
                                  customers.isEmpty
                                      ? 'لا يوجد عملاء مضافين حتى الآن'
                                      : 'لا توجد نتائج مطابقة للبحث أو التصفية',
                                  style: TextStyle(color: Colors.grey.shade600, fontSize: 16),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final customer = filtered[index];
                            return _buildCustomerCard(
                              context,
                              customer,
                              now,
                              canLogActivity:
                                  currentUser != null && currentUser.isActive,
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Text('حدث خطأ في جلب البيانات: $err', style: const TextStyle(color: Colors.red)),
          ),
        ),
      ),
    );
  }

  Widget _buildFollowUpSummaryChip({
    required String label,
    required int count,
    required Color color,
    required IconData icon,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Material(
      color: isActive ? color.withValues(alpha: 0.14) : Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isActive ? color : color.withValues(alpha: 0.35),
              width: isActive ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  count.toString(),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatsRow({
    required int total,
    required int fresh,
    required int followUp,
    required int closed,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double cardWidth;
        if (constraints.maxWidth < 480) {
          cardWidth = constraints.maxWidth;
        } else if (constraints.maxWidth < 900) {
          cardWidth = (constraints.maxWidth - 12) / 2;
        } else {
          cardWidth = (constraints.maxWidth - 36) / 4;
        }

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _buildStatCard(
              title: 'إجمالي العملاء',
              value: total.toString(),
              icon: Icons.people_alt_outlined,
              color: AppTheme.primaryColor,
              width: cardWidth,
            ),
            _buildStatCard(
              title: 'جديد (Fresh)',
              value: fresh.toString(),
              icon: Icons.fiber_new,
              color: Colors.blue,
              width: cardWidth,
            ),
            _buildStatCard(
              title: 'متابعة (Follow Up)',
              value: followUp.toString(),
              icon: Icons.update,
              color: Colors.purple,
              width: cardWidth,
            ),
            _buildStatCard(
              title: 'مكتمل (Closed)',
              value: closed.toString(),
              icon: Icons.check_circle_outline,
              color: Colors.green,
              width: cardWidth,
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required double width,
  }) {
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    const SizedBox(height: 4),
                    Text(
                      value,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildP1Badges(Customer customer, DateTime now) {
    final badges = <Widget>[];

    if (customer.leadSource != null) {
      final src = customer.leadSource!;
      badges.add(
        _buildCompactBadge(
          label: AppConstants.leadSourceLabel(src),
          color: AppConstants.leadSourceColor(src),
          icon: AppConstants.leadSourceIcon(src),
        ),
      );
    }

    if (customer.status == AppConstants.statusLost &&
        customer.lostReason != null) {
      final reason = customer.lostReason!;
      badges.add(
        _buildCompactBadge(
          label: 'السبب: ${AppConstants.lostReasonLabel(reason)}',
          color: AppConstants.lostReasonColor(reason),
          icon: AppConstants.lostReasonIcon(reason),
        ),
      );
    }

    if (customer.hasFollowUp) {
      final dueLocal = customer.nextFollowUpAt!.toLocal();
      final isOverdue = customer.isFollowUpOverdueAt(now);
      final isToday = customer.isFollowUpDueTodayAt(now);
      final Color color;
      final IconData icon;
      final String label;
      if (isOverdue) {
        color = Colors.red.shade700;
        icon = Icons.warning_amber_rounded;
        label = 'متأخرة • ${DateFormat('MM/dd').format(dueLocal)}';
      } else if (isToday) {
        color = Colors.orange.shade800;
        icon = Icons.today_outlined;
        label = 'اليوم • ${DateFormat('HH:mm').format(dueLocal)}';
      } else {
        color = AppTheme.primaryColor;
        icon = Icons.event_outlined;
        label = 'قادمة • ${DateFormat('MM/dd').format(dueLocal)}';
      }
      final tooltip = customer.followUpType != null
          ? '${AppConstants.followUpTypeLabel(customer.followUpType!)} - ${DateFormat('yyyy/MM/dd HH:mm').format(dueLocal)}'
          : DateFormat('yyyy/MM/dd HH:mm').format(dueLocal);
      badges.add(
        Tooltip(
          message: tooltip,
          child: _buildCompactBadge(
            label: label,
            color: color,
            icon: icon,
          ),
        ),
      );
    }

    if (badges.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 6, runSpacing: 6, children: badges);
  }

  Widget _buildCompactBadge({
    required String label,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerCard(
    BuildContext context,
    Customer customer,
    DateTime now, {
    required bool canLogActivity,
  }) {
    final currencyFormatter = NumberFormat('#,###');

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CustomerDetailsScreen(customer: customer),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: context.isMobile
              ? _buildMobileCustomerItem(
                  customer,
                  currencyFormatter,
                  now,
                  canLogActivity: canLogActivity,
                )
              : _buildDesktopCustomerItem(
                  customer,
                  currencyFormatter,
                  now,
                  canLogActivity: canLogActivity,
                ),
        ),
      ),
    );
  }

  Widget _buildMobileCustomerItem(
    Customer customer,
    NumberFormat currencyFormatter,
    DateTime now, {
    required bool canLogActivity,
  }) {
    final badges = _buildP1Badges(customer, now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.1),
              child: const Icon(Icons.person, size: 20, color: AppTheme.primaryColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    customer.phone,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppConstants.statusColor(customer.status).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppConstants.statusColor(customer.status).withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                AppConstants.statusLabel(customer.status),
                style: TextStyle(
                  color: AppConstants.statusColor(customer.status),
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
        const Divider(height: 18),
        Row(
          children: [
            Icon(Icons.apartment, size: 14, color: Colors.grey.shade600),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                '${customer.projectName ?? 'بدون مشروع'} - ${customer.unitName ?? 'بدون وحدة'}',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (badges is! SizedBox) ...[
          const SizedBox(height: 8),
          badges,
        ],
        const SizedBox(height: 6),
        CustomerContactActions(
          customer: customer,
          compact: true,
          canLogActivity: canLogActivity,
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                '${currencyFormatter.format(customer.price)} ${AppConstants.currency}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                  fontSize: 14,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  DateFormat('yyyy/MM/dd').format(customer.createdAt),
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_left, size: 18, color: Colors.grey),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDesktopCustomerItem(
    Customer customer,
    NumberFormat currencyFormatter,
    DateTime now, {
    required bool canLogActivity,
  }) {
    final badges = _buildP1Badges(customer, now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.1),
              child: const Icon(Icons.person, color: AppTheme.primaryColor),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    customer.phone,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.projectName ?? 'بدون مشروع',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    customer.unitName ?? 'بدون وحدة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${currencyFormatter.format(customer.price)} ${AppConstants.currency}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    DateFormat('yyyy/MM/dd').format(customer.createdAt),
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppConstants.statusColor(customer.status).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppConstants.statusColor(customer.status).withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                AppConstants.statusLabel(customer.status),
                style: TextStyle(
                  color: AppConstants.statusColor(customer.status),
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 4),
            CustomerContactActions(
              customer: customer,
              compact: true,
              canLogActivity: canLogActivity,
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_left, color: Colors.grey),
          ],
        ),
        if (badges is! SizedBox) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 56),
            child: badges,
          ),
        ],
      ],
    );
  }
}
