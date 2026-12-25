import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../core/widgets/whatsapp_logo_icon.dart';
import '../../analytics/domain/team_analytics_models.dart';
import '../../analytics/presentation/team_analytics_screen.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_model.dart';
import '../../auth/presentation/login_screen.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/domain/customer_model.dart';
import '../../customers/presentation/add_customer_dialog.dart';
import '../../customers/presentation/customer_details_screen.dart';
import '../../customers/presentation/widgets/customer_contact_actions.dart';
import '../../customers/presentation/widgets/export_customers_dialog.dart';
import '../../customers/presentation/widgets/import_customers_dialog.dart';
import '../../customers/presentation/widgets/reassign_lead_dialog.dart';
import '../../notifications/presentation/widgets/notification_bell_button.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../properties/data/property_repository.dart';
import '../../properties/data/shared_property_repository.dart';
import '../../properties/presentation/properties_screen.dart';
import '../../sales/presentation/admin_sales_screen.dart';
import 'fresh_leads_screen.dart';

class _ProjectFilterOption {
  final String id;
  final String baseName;
  final String? developerName;
  final bool isShared;
  final String label;

  const _ProjectFilterOption({
    required this.id,
    required this.baseName,
    this.developerName,
    required this.isShared,
    required this.label,
  });
}

class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  static const List<String> _followUpFilterOptions = [
    'all',
    'overdue',
    'today',
    'upcoming',
    'none',
  ];

  int _selectedTab = 0;

  // Customers tab filter state
  final _searchController = TextEditingController();
  final _archiveSearchController = TextEditingController();
  String _selectedSalesFilter = 'all';
  String _selectedStatusFilter = 'all';
  String _selectedProjectFilter = 'all';
  String _selectedLeadSourceFilter = 'all';
  String _selectedFollowUpFilter = 'all';

  // Bulk reassign selection state
  bool _isSelectionMode = false;
  final Set<String> _selectedCustomerIds = {};

  @override
  void dispose() {
    _searchController.dispose();
    _archiveSearchController.dispose();
    super.dispose();
  }

  String _rawUserLabel(AppUser user) {
    final name = user.name.trim();
    final email = user.email.trim();
    return name.isNotEmpty
        ? name
        : (email.isNotEmpty ? email : AppConstants.msgUnknownEmployee);
  }

  String _formatUserLabel(AppUser user) {
    final base = _rawUserLabel(user);
    return user.isActive ? base : '$base (معطل)';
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

  void _openProfile() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  void _clearCustomerFilters() {
    _searchController.clear();
    setState(() {
      _selectedSalesFilter = 'all';
      _selectedStatusFilter = 'all';
      _selectedProjectFilter = 'all';
      _selectedLeadSourceFilter = 'all';
      _selectedFollowUpFilter = 'all';
    });
  }

  Future<void> _openReassignDialog({
    required List<Customer> customers,
    String? excludeSalesId,
    bool clearSelectionOnSuccess = false,
  }) async {
    if (customers.isEmpty) return;
    final reassigned = await showDialog<bool>(
      context: context,
      builder: (_) => ReassignLeadDialog(
        customers: customers,
        excludeSalesId: excludeSalesId,
      ),
    );
    if (reassigned == true && mounted && clearSelectionOnSuccess) {
      setState(() {
        _selectedCustomerIds.clear();
        _isSelectionMode = false;
      });
    }
  }

  Future<void> _restoreCustomer(Customer customer) async {
    final currentAdmin = ref.read(currentUserProfileProvider).valueOrNull;
    if (currentAdmin == null || !currentAdmin.isActive || !currentAdmin.isAdmin) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(AppConstants.msgArchivePermissionDenied),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text(
            'استرجاع العميل',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text(
            'هل تريد استرجاع العميل "${customer.name}" إلى قائمة العملاء النشطين؟',
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('استرجاع'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(customerRepositoryProvider).restoreCustomer(
            customer: customer,
            actorId: currentAdmin.uid,
            actorName: CustomerRepository.actorNameFor(currentAdmin),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(AppConstants.msgCustomerRestored),
          backgroundColor: Colors.teal.shade700,
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.red),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (e.code == 'permission-denied' || e.code == 'unauthenticated')
                ? AppConstants.msgArchivePermissionDenied
                : (e.message ?? AppConstants.msgGenericError),
          ),
          backgroundColor: Colors.red,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(AppConstants.msgGenericError),
          backgroundColor: Colors.red,
        ),
      );
    }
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
    final currentAdmin = ref.watch(currentUserProfileProvider).valueOrNull;
    final allCustomers = ref.watch(adminCustomersProvider).valueOrNull ?? [];
    final salesList = ref.watch(adminSalesListProvider).valueOrNull ?? [];
    final projectsAsync = ref.watch(projectsProvider);
    final sharedUnitsAsync = ref.watch(sharedUnitsStreamProvider);

    final optionsById = <String, _ProjectFilterOption>{};
    for (final p in projectsAsync.valueOrNull ?? const []) {
      final id = p.id.trim();
      if (id.isEmpty) continue;
      final name = p.name.trim();
      final baseName = name.isNotEmpty ? name : id;
      optionsById.putIfAbsent(
        id,
        () => _ProjectFilterOption(
          id: id,
          baseName: baseName,
          isShared: false,
          label: baseName,
        ),
      );
    }
    for (final u in sharedUnitsAsync.valueOrNull ?? const []) {
      final id = u.sourceProjectId.trim();
      if (id.isEmpty) continue;
      final baseName = u.projectName.trim().isNotEmpty
          ? u.projectName.trim()
          : 'مشروع عام';
      final devName = u.developerName.trim();
      final label = devName.isNotEmpty
          ? '$baseName ($devName)'
          : '$baseName (مطور)';
      optionsById.putIfAbsent(
        id,
        () => _ProjectFilterOption(
          id: id,
          baseName: baseName,
          developerName: devName.isNotEmpty ? devName : null,
          isShared: true,
          label: label,
        ),
      );
    }

    // Distinguish local/shared entries with identical names or colliding labels
    // using only grounded fields (source type, developer name, and stable ID).
    final sharedBaseNames = {
      for (final opt in optionsById.values)
        if (opt.isShared) opt.baseName.toLowerCase(),
    };
    final qualifiedOptions = optionsById.values.map((opt) {
      if (!opt.isShared && sharedBaseNames.contains(opt.baseName.toLowerCase())) {
        return _ProjectFilterOption(
          id: opt.id,
          baseName: opt.baseName,
          developerName: opt.developerName,
          isShared: opt.isShared,
          label: '${opt.baseName} (محلي)',
        );
      }
      return opt;
    }).toList();

    final labelCounts = <String, int>{};
    for (final opt in qualifiedOptions) {
      final key = opt.label.trim().toLowerCase();
      labelCounts[key] = (labelCounts[key] ?? 0) + 1;
    }

    final projectOptions = qualifiedOptions.map((opt) {
      final key = opt.label.trim().toLowerCase();
      if ((labelCounts[key] ?? 0) > 1) {
        return _ProjectFilterOption(
          id: opt.id,
          baseName: opt.baseName,
          developerName: opt.developerName,
          isShared: opt.isShared,
          label: '${opt.label} • ${opt.id}',
        );
      }
      return opt;
    }).toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

    final String? projectFilterHelperText;
    if (projectsAsync.isLoading && sharedUnitsAsync.isLoading && projectOptions.isEmpty) {
      projectFilterHelperText = 'جاري تحميل المشاريع...';
    } else if (projectsAsync.hasError && sharedUnitsAsync.hasError) {
      projectFilterHelperText = 'تعذر تحميل المشاريع';
    } else if (sharedUnitsAsync.hasError) {
      projectFilterHelperText = 'تعذر تحميل مشاريع المطورين';
    } else if (projectsAsync.hasError) {
      projectFilterHelperText = 'تعذر تحميل المشاريع المحلية';
    } else if (sharedUnitsAsync.isLoading) {
      projectFilterHelperText = 'جاري مزامنة مشاريع المطورين...';
    } else if (projectsAsync.isLoading) {
      projectFilterHelperText = 'جاري تحميل المشاريع المحلية...';
    } else if (projectOptions.isEmpty) {
      projectFilterHelperText = 'لا توجد مشاريع متاحة حالياً';
    } else {
      projectFilterHelperText = null;
    }

    final canReassign =
        currentAdmin != null && currentAdmin.isActive && currentAdmin.isAdmin;

    final Map<String, String> salesMap = {};
    final List<AnalyticsUserRef> analyticsUsers = [];
    if (currentAdmin != null) {
      salesMap[currentAdmin.uid] = _formatUserLabel(currentAdmin);
      analyticsUsers.add(
        AnalyticsUserRef(
          uid: currentAdmin.uid,
          displayName: _rawUserLabel(currentAdmin),
          isActive: currentAdmin.isActive,
        ),
      );
    }
    for (final s in salesList) {
      salesMap[s.uid] = _formatUserLabel(s);
      analyticsUsers.add(
        AnalyticsUserRef(
          uid: s.uid,
          displayName: _rawUserLabel(s),
          isActive: s.isActive,
        ),
      );
    }

    final now = DateTime.now();

    // Split active vs archived client-side so legacy docs lacking isArchived stay active
    final activeCustomers = allCustomers.where((c) => !c.isArchived).toList();
    final archivedCustomers = allCustomers.where((c) => c.isArchived).toList();

    // Calculate Summary Stats (active customers only)
    final totalSales = salesList.length;
    final totalCustomers = activeCustomers.length;
    final freshLeads = activeCustomers
        .where((c) => c.status == AppConstants.statusFresh)
        .length;
    final closedLeads = activeCustomers
        .where((c) => c.status == AppConstants.statusClosed)
        .length;
    final overdueFollowUps =
        activeCustomers.where((c) => c.isFollowUpOverdueAt(now)).length;
    final todayFollowUps =
        activeCustomers.where((c) => c.isFollowUpDueTodayAt(now)).length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(Icons.admin_panel_settings, color: AppTheme.primaryColor),
              const SizedBox(width: 10),
              const Flexible(
                child: Text(
                  'لوحة إدارة الشركة',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (currentAdmin != null && !context.isMobile) ...[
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
                        currentAdmin.name.trim().isNotEmpty
                            ? currentAdmin.name.trim()
                            : currentAdmin.email,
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
            const NotificationBellButton(),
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
        body: SingleChildScrollView(
          padding: context.screenPadding,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Top Statistics Row
                  _buildStatsRow(
                    totalSales: totalSales,
                    totalCustomers: totalCustomers,
                    freshLeads: freshLeads,
                    closedLeads: closedLeads,
                  ),
                  const SizedBox(height: 12),

                  // 1b. Follow-up Summary Chips
                  _buildFollowUpSummaryRow(
                    overdueCount: overdueFollowUps,
                    todayCount: todayFollowUps,
                  ),
                  const SizedBox(height: 20),

                  // 2. Navigation Tabs
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _buildTabButton(0, 'كل العملاء', Icons.people_alt_outlined),
                          _buildTabButton(1, 'فريق المبيعات', Icons.badge_outlined),
                          _buildTabButton(2, 'العملاء الجدد', Icons.fiber_new),
                          _buildTabButton(3, 'المشاريع والوحدات', Icons.apartment_outlined),
                          _buildTabButton(
                            4,
                            'الأرشيف (${archivedCustomers.length})',
                            Icons.archive_outlined,
                          ),
                          if (canReassign)
                            _buildTabButton(
                              5,
                              'التحليلات',
                              Icons.bar_chart_outlined,
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3. Tab Body
                  _buildTabContent(
                    salesMap: salesMap,
                    analyticsUsers: analyticsUsers,
                    allCustomers: allCustomers,
                    projectOptions: projectOptions,
                    projectFilterHelperText: projectFilterHelperText,
                    activeCustomers: activeCustomers,
                    archivedCustomers: archivedCustomers,
                    canReassign: canReassign,
                    now: now,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFollowUpSummaryRow({
    required int overdueCount,
    required int todayCount,
  }) {
    final isOverdueActive =
        _selectedTab == 0 && _selectedFollowUpFilter == 'overdue';
    final isTodayActive =
        _selectedTab == 0 && _selectedFollowUpFilter == 'today';

    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        _buildFollowUpSummaryChip(
          label: 'متابعات متأخرة',
          count: overdueCount,
          color: Colors.red.shade700,
          icon: Icons.warning_amber_rounded,
          isActive: isOverdueActive,
          onTap: () {
            setState(() {
              _selectedTab = 0;
              _selectedFollowUpFilter = isOverdueActive ? 'all' : 'overdue';
            });
          },
        ),
        _buildFollowUpSummaryChip(
          label: 'متابعات اليوم',
          count: todayCount,
          color: Colors.orange.shade800,
          icon: Icons.today_outlined,
          isActive: isTodayActive,
          onTap: () {
            setState(() {
              _selectedTab = 0;
              _selectedFollowUpFilter = isTodayActive ? 'all' : 'today';
            });
          },
        ),
      ],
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

  Widget _buildTabButton(int index, String title, IconData icon) {
    final isSelected = _selectedTab == index;
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: isSelected ? AppTheme.primaryColor : Colors.white,
        foregroundColor: isSelected ? Colors.white : AppTheme.textPrimary,
        elevation: 0,
        side: BorderSide(
          color: isSelected ? AppTheme.primaryColor : AppTheme.borderColor,
        ),
      ),
      icon: Icon(icon, size: 18),
      label: Text(title),
      onPressed: () => setState(() => _selectedTab = index),
    );
  }

  Widget _buildTabContent({
    required Map<String, String> salesMap,
    required List<AnalyticsUserRef> analyticsUsers,
    required List<Customer> allCustomers,
    required List<_ProjectFilterOption> projectOptions,
    required String? projectFilterHelperText,
    required List<Customer> activeCustomers,
    required List<Customer> archivedCustomers,
    required bool canReassign,
    required DateTime now,
  }) {
    switch (_selectedTab) {
      case 0:
        return _buildCustomersTab(
          salesMap: salesMap,
          projectOptions: projectOptions,
          projectFilterHelperText: projectFilterHelperText,
          customers: activeCustomers,
          canReassign: canReassign,
          now: now,
        );
      case 1:
        return const AdminSalesScreen();
      case 2:
        return const FreshLeadsScreen();
      case 3:
        return const PropertiesScreen();
      case 4:
        return _buildArchivedTab(
          salesMap: salesMap,
          archivedCustomers: archivedCustomers,
          canRestore: canReassign,
        );
      case 5:
        if (!canReassign) return const SizedBox.shrink();
        return TeamAnalyticsScreen(
          customers: allCustomers,
          salesUsers: analyticsUsers,
          canAccess: canReassign,
        );
      default:
        return const SizedBox();
    }
  }

  Widget _buildArchivedTab({
    required Map<String, String> salesMap,
    required List<Customer> archivedCustomers,
    required bool canRestore,
  }) {
    final currencyFormatter = NumberFormat('#,###');
    final dateFormatter = DateFormat('yyyy/MM/dd');
    final query = _archiveSearchController.text.trim().toLowerCase();

    final filtered = archivedCustomers.where((c) {
      if (query.isEmpty) return true;
      return c.name.toLowerCase().contains(query) ||
          c.phone.contains(query) ||
          (c.projectName?.toLowerCase().contains(query) ?? false) ||
          (salesMap[c.salesId]?.toLowerCase().contains(query) ?? false);
    }).toList();

    return Column(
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
                Icon(Icons.archive_outlined, color: Colors.brown.shade700),
                const SizedBox(width: 8),
                Text(
                  'الأرشيف (${filtered.length})',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('تصدير'),
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => ExportCustomersDialog(
                        customers: filtered,
                        salesMap: salesMap,
                        viewLabel: 'العملاء المؤرشفون',
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              controller: _archiveSearchController,
              decoration: InputDecoration(
                hintText: 'بحث في الأرشيف بالاسم أو رقم الهاتف أو المشروع...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _archiveSearchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _archiveSearchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Card(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(48),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.archive_outlined,
                      size: 48,
                      color: Colors.brown.shade300,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      archivedCustomers.isEmpty
                          ? 'لا يوجد عملاء مؤرشفون حالياً.'
                          : 'لا توجد نتائج مطابقة للبحث في الأرشيف.',
                      style: const TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final customer = filtered[index];
              final salesName =
                  salesMap[customer.salesId] ?? AppConstants.msgUnknownEmployee;
              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            CustomerDetailsScreen(customer: customer),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor:
                                  Colors.brown.withValues(alpha: 0.12),
                              child: Icon(
                                Icons.archive_outlined,
                                color: Colors.brown.shade700,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    customer.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    customer.phone,
                                    textDirection: TextDirection.ltr,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.brown.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.brown.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                'مؤرشف',
                                style: TextStyle(
                                  color: Colors.brown.shade800,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 16,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Wrap(
                              spacing: 14,
                              runSpacing: 4,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.badge,
                                      size: 14,
                                      color: Colors.grey.shade700,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      salesName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12.5,
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '${customer.projectName ?? 'بدون مشروع'} - ${customer.unitName ?? 'بدون وحدة'}',
                                  style: TextStyle(
                                    color: Colors.grey.shade700,
                                    fontSize: 12.5,
                                  ),
                                ),
                                Text(
                                  '${currencyFormatter.format(customer.price)} ${AppConstants.currency}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                if (customer.archivedAt != null)
                                  Text(
                                    'أُرشف: ${dateFormatter.format(customer.archivedAt!.toLocal())}',
                                    style: TextStyle(
                                      color: Colors.brown.shade700,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                            if (canRestore)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.teal.shade700,
                                  side: BorderSide(color: Colors.teal.shade300),
                                ),
                                icon: const Icon(
                                  Icons.unarchive_outlined,
                                  size: 18,
                                ),
                                label: const Text('استرجاع'),
                                onPressed: () => _restoreCustomer(customer),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildCustomersTab({
    required Map<String, String> salesMap,
    required List<_ProjectFilterOption> projectOptions,
    required String? projectFilterHelperText,
    required List<Customer> customers,
    required bool canReassign,
    required DateTime now,
  }) {
    final currencyFormatter = NumberFormat('#,###');
    final query = _searchController.text.trim().toLowerCase();

    // [SEC-16]: Guard all dropdown values against item membership
    final effectiveSalesFilter =
        _selectedSalesFilter == 'all' || salesMap.containsKey(_selectedSalesFilter)
            ? _selectedSalesFilter
            : 'all';
    final effectiveStatusFilter = _selectedStatusFilter == 'all' ||
            AppConstants.allStatuses.contains(_selectedStatusFilter)
        ? _selectedStatusFilter
        : 'all';
    final projectIds = {for (final p in projectOptions) p.id};
    final effectiveProjectFilter =
        _selectedProjectFilter == 'all' || projectIds.contains(_selectedProjectFilter)
            ? _selectedProjectFilter
            : 'all';
    final effectiveLeadSourceFilter = _selectedLeadSourceFilter == 'all' ||
            AppConstants.allLeadSources.contains(_selectedLeadSourceFilter)
        ? _selectedLeadSourceFilter
        : 'all';
    final effectiveFollowUpFilter =
        _followUpFilterOptions.contains(_selectedFollowUpFilter)
            ? _selectedFollowUpFilter
            : 'all';

    // Apply multi-field filtering
    final filtered = customers.where((c) {
      final matchesSales =
          effectiveSalesFilter == 'all' || c.salesId == effectiveSalesFilter;
      final matchesStatus =
          effectiveStatusFilter == 'all' || c.status == effectiveStatusFilter;
      final matchesProject =
          effectiveProjectFilter == 'all' || c.projectId == effectiveProjectFilter;
      final matchesLeadSource = effectiveLeadSourceFilter == 'all' ||
          c.leadSource == effectiveLeadSourceFilter;
      final matchesFollowUp =
          _matchesFollowUpFilter(c, effectiveFollowUpFilter, now);

      final matchesSearch = query.isEmpty ||
          c.name.toLowerCase().contains(query) ||
          c.phone.contains(query) ||
          (c.projectName?.toLowerCase().contains(query) ?? false) ||
          (salesMap[c.salesId]?.toLowerCase().contains(query) ?? false);

      return matchesSales &&
          matchesStatus &&
          matchesProject &&
          matchesLeadSource &&
          matchesFollowUp &&
          matchesSearch;
    }).toList();

    final hasActiveFilters = query.isNotEmpty ||
        effectiveSalesFilter != 'all' ||
        effectiveStatusFilter != 'all' ||
        effectiveProjectFilter != 'all' ||
        effectiveLeadSourceFilter != 'all' ||
        effectiveFollowUpFilter != 'all';

    final selectedCustomers =
        customers.where((c) => _selectedCustomerIds.contains(c.id)).toList();
    final filteredIds = filtered.map((c) => c.id).toSet();
    final allFilteredSelected = filtered.isNotEmpty &&
        filteredIds.every(_selectedCustomerIds.contains);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header & Actions
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              'كل عملاء الشركة (${filtered.length})',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (canReassign && customers.isNotEmpty)
                  OutlinedButton.icon(
                    style: _isSelectionMode
                        ? OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primaryColor,
                            side: const BorderSide(color: AppTheme.primaryColor),
                            backgroundColor:
                                AppTheme.primaryColor.withValues(alpha: 0.08),
                          )
                        : null,
                    icon: Icon(
                      _isSelectionMode ? Icons.close : Icons.checklist_outlined,
                      size: 18,
                    ),
                    label: Text(_isSelectionMode ? 'إلغاء التحديد' : 'تحديد متعدد'),
                    onPressed: () {
                      setState(() {
                        _isSelectionMode = !_isSelectionMode;
                        if (!_isSelectionMode) {
                          _selectedCustomerIds.clear();
                        }
                      });
                    },
                  ),
                if (canReassign)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.upload_file_outlined, size: 18),
                    label: const Text('استيراد'),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (_) => const ImportCustomersDialog(),
                      );
                    },
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('تصدير'),
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => ExportCustomersDialog(
                        customers: filtered,
                        salesMap: salesMap,
                        viewLabel: 'العملاء النشطون',
                      ),
                    );
                  },
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('إضافة عميل جديد'),
                  onPressed: () {
                    final admin = ref.read(currentUserProfileProvider).valueOrNull;
                    showDialog(
                      context: context,
                      builder: (_) => AddCustomerDialog(adminUser: admin),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Filter Controls Bar
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 650;
                final double fullWidth = constraints.maxWidth;
                final double halfWidth = (constraints.maxWidth - 12) / 2;
                final double fieldWidth =
                    isCompact ? (fullWidth < 450 ? fullWidth : halfWidth) : 175;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Search Input
                        SizedBox(
                          width: isCompact ? fullWidth : 260,
                          child: TextField(
                            controller: _searchController,
                            decoration: InputDecoration(
                              hintText: 'بحث باسم العميل أو رقم الهاتف...',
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

                        // Sales Filter
                        SizedBox(
                          width: isCompact ? fullWidth : 195,
                          child: DropdownButtonFormField<String>(
                            value: effectiveSalesFilter,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'مسؤول المبيعات'),
                            items: [
                              const DropdownMenuItem(
                                value: 'all',
                                child: Text('جميع المبيعات'),
                              ),
                              ...salesMap.entries.map(
                                (e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value, overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedSalesFilter = val);
                            },
                          ),
                        ),

                        // Status Filter
                        SizedBox(
                          width: fieldWidth,
                          child: DropdownButtonFormField<String>(
                            value: effectiveStatusFilter,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'الحالة'),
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
                              if (val != null) setState(() => _selectedStatusFilter = val);
                            },
                          ),
                        ),

                        // Project Filter (local + synchronized developer projects)
                        SizedBox(
                          width: fieldWidth,
                          child: DropdownButtonFormField<String>(
                            value: effectiveProjectFilter,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'المشروع',
                              helperText: projectFilterHelperText,
                              helperMaxLines: 2,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: 'all',
                                child: Text('جميع المشاريع'),
                              ),
                              ...projectOptions.map(
                                (p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(
                                    p.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedProjectFilter = val);
                            },
                          ),
                        ),

                        // Lead Source Filter
                        SizedBox(
                          width: fieldWidth,
                          child: DropdownButtonFormField<String>(
                            value: effectiveLeadSourceFilter,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'المصدر'),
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

                        // Follow-up State Filter
                        SizedBox(
                          width: fieldWidth,
                          child: DropdownButtonFormField<String>(
                            value: effectiveFollowUpFilter,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'المتابعة'),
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
                          onPressed: _clearCustomerFilters,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),

        // Bulk Reassign Action Bar
        if (canReassign && _isSelectionMode) ...[
          const SizedBox(height: 12),
          Card(
            color: AppTheme.primaryColor.withValues(alpha: 0.06),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: AppTheme.primaryColor.withValues(alpha: 0.35),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        'المحدد: ${selectedCustomers.length}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      TextButton.icon(
                        icon: Icon(
                          allFilteredSelected
                              ? Icons.deselect
                              : Icons.select_all,
                          size: 18,
                        ),
                        label: Text(
                          allFilteredSelected
                              ? 'إلغاء تحديد المعروض'
                              : 'تحديد الكل (${filtered.length})',
                        ),
                        onPressed: filtered.isEmpty
                            ? null
                            : () {
                                setState(() {
                                  if (allFilteredSelected) {
                                    _selectedCustomerIds.removeAll(filteredIds);
                                  } else {
                                    _selectedCustomerIds.addAll(filteredIds);
                                  }
                                });
                              },
                      ),
                      if (_selectedCustomerIds.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            setState(() => _selectedCustomerIds.clear());
                          },
                          child: const Text('مسح التحديد'),
                        ),
                    ],
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: Text('نقل المحدد (${selectedCustomers.length})'),
                    onPressed: selectedCustomers.isEmpty
                        ? null
                        : () => _openReassignDialog(
                              customers: selectedCustomers,
                              clearSelectionOnSuccess: true,
                            ),
                  ),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 12),

        // Customers List
        if (filtered.isEmpty)
          Card(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(48),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.people_outline, size: 48, color: Colors.grey.shade400),
                    const SizedBox(height: 12),
                    const Text(
                      'لا توجد نتائج مطابقة للبحث أو التصفية.',
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final customer = filtered[index];
              final salesName =
                  salesMap[customer.salesId] ?? AppConstants.msgUnknownEmployee;
              final isSelected = _selectedCustomerIds.contains(customer.id);

              void toggleSelection() {
                setState(() {
                  if (isSelected) {
                    _selectedCustomerIds.remove(customer.id);
                  } else {
                    _selectedCustomerIds.add(customer.id);
                  }
                });
              }

              return Card(
                shape: isSelected && _isSelectionMode
                    ? RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(
                          color: AppTheme.primaryColor,
                          width: 1.5,
                        ),
                      )
                    : null,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    if (canReassign && _isSelectionMode) {
                      toggleSelection();
                      return;
                    }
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
                            salesName,
                            currencyFormatter,
                            now: now,
                            canReassign: canReassign,
                            isSelectionMode: canReassign && _isSelectionMode,
                            isSelected: isSelected,
                            onToggleSelection: toggleSelection,
                          )
                        : _buildDesktopCustomerItem(
                            customer,
                            salesName,
                            currencyFormatter,
                            now: now,
                            canReassign: canReassign,
                            isSelectionMode: canReassign && _isSelectionMode,
                            isSelected: isSelected,
                            onToggleSelection: toggleSelection,
                          ),
                  ),
                ),
              );
            },
          ),
      ],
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
          iconWidget: src == AppConstants.leadSourceWhatsapp
              ? const WhatsappLogoIcon(size: 13)
              : null,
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
    Widget? iconWidget,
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
          iconWidget ?? Icon(icon, size: 13, color: color),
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

  Widget _buildMobileCustomerItem(
    Customer customer,
    String salesName,
    NumberFormat currencyFormatter, {
    required DateTime now,
    required bool canReassign,
    required bool isSelectionMode,
    required bool isSelected,
    required VoidCallback onToggleSelection,
  }) {
    final badges = _buildP1Badges(customer, now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top line: Checkbox/Avatar, Name, Status Badge
        Row(
          children: [
            if (isSelectionMode) ...[
              Checkbox(
                value: isSelected,
                visualDensity: VisualDensity.compact,
                activeColor: AppTheme.primaryColor,
                onChanged: (_) => onToggleSelection(),
              ),
              const SizedBox(width: 2),
            ] else ...[
              CircleAvatar(
                radius: 18,
                backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.1),
                child: const Icon(Icons.person, size: 20, color: AppTheme.primaryColor),
              ),
              const SizedBox(width: 10),
            ],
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
        // Middle line: Sales Rep & Project / Unit
        Row(
          children: [
            Icon(Icons.badge, size: 14, color: Colors.grey.shade700),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                salesName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Icon(Icons.apartment, size: 14, color: Colors.grey.shade600),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                '${customer.projectName ?? 'بدون مشروع'} - ${customer.unitName ?? 'بدون وحدة'}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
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
        if (!isSelectionMode) ...[
          const SizedBox(height: 6),
          CustomerContactActions(
            customer: customer,
            compact: true,
            canLogActivity: canReassign,
          ),
        ],
        const SizedBox(height: 8),
        // Bottom line: Price, Quick Reassign, Date, and Chevron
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
                  color: AppTheme.textPrimary,
                  fontSize: 14,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canReassign && !isSelectionMode)
                  IconButton(
                    icon: const Icon(Icons.swap_horiz, size: 20),
                    tooltip: 'نقل العميل',
                    color: AppTheme.primaryColor,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _openReassignDialog(
                      customers: [customer],
                      excludeSalesId: customer.salesId,
                    ),
                  ),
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
    String salesName,
    NumberFormat currencyFormatter, {
    required DateTime now,
    required bool canReassign,
    required bool isSelectionMode,
    required bool isSelected,
    required VoidCallback onToggleSelection,
  }) {
    final badges = _buildP1Badges(customer, now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (isSelectionMode) ...[
              Checkbox(
                value: isSelected,
                activeColor: AppTheme.primaryColor,
                onChanged: (_) => onToggleSelection(),
              ),
              const SizedBox(width: 4),
            ] else ...[
              CircleAvatar(
                backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.1),
                child: const Icon(Icons.person, color: AppTheme.primaryColor),
              ),
              const SizedBox(width: 16),
            ],
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    customer.phone,
                    textDirection: TextDirection.ltr,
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
                  Row(
                    children: [
                      Icon(Icons.badge, size: 16, color: Colors.grey.shade700),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          salesName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${customer.projectName ?? 'بدون مشروع'} - ${customer.unitName ?? 'بدون وحدة'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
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
                      color: AppTheme.textPrimary,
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
            if (!isSelectionMode) ...[
              const SizedBox(width: 4),
              CustomerContactActions(
                customer: customer,
                compact: true,
                canLogActivity: canReassign,
              ),
            ],
            if (canReassign && !isSelectionMode) ...[
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.swap_horiz, size: 20),
                tooltip: 'نقل العميل',
                color: AppTheme.primaryColor,
                onPressed: () => _openReassignDialog(
                  customers: [customer],
                  excludeSalesId: customer.salesId,
                ),
              ),
            ],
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

  Widget _buildStatsRow({
    required int totalSales,
    required int totalCustomers,
    required int freshLeads,
    required int closedLeads,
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
              title: 'إجمالي المبيعات',
              value: totalSales.toString(),
              icon: Icons.badge_outlined,
              color: Colors.indigo,
              width: cardWidth,
            ),
            _buildStatCard(
              title: 'إجمالي العملاء',
              value: totalCustomers.toString(),
              icon: Icons.people_alt_outlined,
              color: AppTheme.primaryColor,
              width: cardWidth,
            ),
            _buildStatCard(
              title: 'عملاء جدد (Fresh)',
              value: freshLeads.toString(),
              icon: Icons.fiber_new,
              color: Colors.blue,
              width: cardWidth,
            ),
            _buildStatCard(
              title: 'صفقات مكتملة (Closed)',
              value: closedLeads.toString(),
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
}
