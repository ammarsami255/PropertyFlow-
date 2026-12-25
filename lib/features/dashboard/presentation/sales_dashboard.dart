import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../core/widgets/whatsapp_logo_icon.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/login_screen.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/domain/customer_model.dart';
import '../../customers/presentation/add_customer_dialog.dart';
import '../../customers/presentation/customer_details_screen.dart';
import '../../customers/presentation/widgets/customer_contact_actions.dart';
import '../../customers/presentation/widgets/export_customers_dialog.dart';
import '../../notifications/presentation/widgets/notification_bell_button.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../properties/presentation/properties_screen.dart';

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
  final _archiveSearchController = TextEditingController();
  String _selectedStatusFilter = 'all';
  String _selectedLeadSourceFilter = 'all';
  String _selectedFollowUpFilter = 'all';
  int _selectedView = 0; // 0: Active, 1: Archived, 2: Properties (read-only)

  // [SEC-17]: One-shot guard preventing duplicate sign-out triggers across rebuilds
  bool _isSigningOutDisabled = false;

  @override
  void dispose() {
    _searchController.dispose();
    _archiveSearchController.dispose();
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

  Future<void> _restoreCustomer(Customer customer) async {
    final currentUser = ref.read(currentUserProfileProvider).valueOrNull;
    if (currentUser == null ||
        !currentUser.isActive ||
        customer.salesId != currentUser.uid) {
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
            actorId: currentUser.uid,
            actorName: CustomerRepository.actorNameFor(currentUser),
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
        body: customersAsync.when(
          data: (customers) {
            // Split active vs archived client-side so legacy docs lacking isArchived stay active
            final activeCustomers =
                customers.where((c) => !c.isArchived).toList();
            final archivedCustomers =
                customers.where((c) => c.isArchived).toList();

            final total = activeCustomers.length;
            final fresh = activeCustomers
                .where((c) => c.status == AppConstants.statusFresh)
                .length;
            final followUp = activeCustomers
                .where((c) => c.status == AppConstants.statusFollowUp)
                .length;
            final closed = activeCustomers
                .where((c) => c.status == AppConstants.statusClosed)
                .length;
            final overdueFollowUps = activeCustomers
                .where((c) => c.isFollowUpOverdueAt(now))
                .length;
            final todayFollowUps = activeCustomers
                .where((c) => c.isFollowUpDueTodayAt(now))
                .length;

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

            // Apply search & filters (active list)
            final query = _searchController.text.trim().toLowerCase();
            final filtered = activeCustomers.where((c) {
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

            final currentSalesLabel = currentUser == null
                ? null
                : (currentUser.name.trim().isNotEmpty
                    ? currentUser.name.trim()
                    : currentUser.email);
            final currentSalesMap = <String, String>{
              if (currentUser != null && currentSalesLabel != null)
                currentUser.uid: currentSalesLabel,
            };

            // Archived search
            final archiveQuery =
                _archiveSearchController.text.trim().toLowerCase();
            final filteredArchived = archivedCustomers.where((c) {
              if (archiveQuery.isEmpty) return true;
              return c.name.toLowerCase().contains(archiveQuery) ||
                  c.phone.contains(archiveQuery) ||
                  (c.projectName?.toLowerCase().contains(archiveQuery) ?? false);
            }).toList();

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
                            isActive: _selectedView == 0 &&
                                effectiveFollowUpFilter == 'overdue',
                            onTap: () {
                              setState(() {
                                _selectedView = 0;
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
                            isActive: _selectedView == 0 &&
                                effectiveFollowUpFilter == 'today',
                            onTap: () {
                              setState(() {
                                _selectedView = 0;
                                _selectedFollowUpFilter =
                                    effectiveFollowUpFilter == 'today'
                                        ? 'all'
                                        : 'today';
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Compact View Toggle
                      _buildViewToggleCard(
                        archivedCount: archivedCustomers.length,
                      ),
                      const SizedBox(height: 18),

                      if (_selectedView == 2) ...[
                        const PropertiesScreen(readOnly: true),
                      ] else if (_selectedView == 1) ...[
                        _buildArchivedSection(
                          context,
                          archivedCustomers: archivedCustomers,
                          filteredArchived: filteredArchived,
                          canRestore:
                              currentUser != null && currentUser.isActive,
                          currentUserId: currentUser?.uid,
                          salesMap: currentSalesMap,
                          defaultSalesLabel: currentSalesLabel,
                        ),
                      ] else ...[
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
                                      salesMap: currentSalesMap,
                                      defaultSalesLabel: currentSalesLabel,
                                      viewLabel: 'عملائي النشطون',
                                    ),
                                  );
                                },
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
                                  activeCustomers.isEmpty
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
                    ],
                  ),
                ),
              ),
            );
          },
          loading: () => _buildUnavailableCustomersScaffoldBody(
            child: _selectedView == 2
                ? const PropertiesScreen(readOnly: true)
                : const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
          ),
          error: (err, _) => _buildUnavailableCustomersScaffoldBody(
            child: _selectedView == 2
                ? const PropertiesScreen(readOnly: true)
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        'حدث خطأ في جلب البيانات: $err',
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildUnavailableCustomersScaffoldBody({required Widget child}) {
    return SingleChildScrollView(
      padding: context.screenPadding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildViewToggleCard(),
              const SizedBox(height: 18),
              child,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildViewToggleCard({int? archivedCount}) {
    final archiveLabel =
        archivedCount != null ? 'الأرشيف ($archivedCount)' : 'الأرشيف';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildViewToggleButton(
              label: 'العملاء النشطون',
              icon: Icons.people_alt_outlined,
              isSelected: _selectedView == 0,
              onTap: () => setState(() => _selectedView = 0),
            ),
            _buildViewToggleButton(
              label: archiveLabel,
              icon: Icons.archive_outlined,
              isSelected: _selectedView == 1,
              onTap: () => setState(() => _selectedView = 1),
            ),
            _buildViewToggleButton(
              label: 'المشاريع والوحدات',
              icon: Icons.apartment_outlined,
              isSelected: _selectedView == 2,
              onTap: () => setState(() => _selectedView = 2),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewToggleButton({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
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
      label: Text(label),
      onPressed: onTap,
    );
  }

  Widget _buildArchivedSection(
    BuildContext context, {
    required List<Customer> archivedCustomers,
    required List<Customer> filteredArchived,
    required bool canRestore,
    required String? currentUserId,
    required Map<String, String> salesMap,
    required String? defaultSalesLabel,
  }) {
    final currencyFormatter = NumberFormat('#,###');
    final dateFormatter = DateFormat('yyyy/MM/dd');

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
                  'الأرشيف (${filteredArchived.length})',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('تصدير'),
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) => ExportCustomersDialog(
                    customers: filteredArchived,
                    salesMap: salesMap,
                    defaultSalesLabel: defaultSalesLabel,
                    viewLabel: 'العملاء المؤرشفون',
                  ),
                );
              },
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
                hintText: 'بحث في الأرشيف بالاسم، رقم الهاتف، أو المشروع...',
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
        if (filteredArchived.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(48),
              child: Column(
                children: [
                  Icon(
                    Icons.archive_outlined,
                    size: 48,
                    color: Colors.brown.shade300,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    archivedCustomers.isEmpty
                        ? 'لا يوجد عملاء مؤرشفون حالياً'
                        : 'لا توجد نتائج مطابقة للبحث في الأرشيف',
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
            itemCount: filteredArchived.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final customer = filteredArchived[index];
              final canRestoreThis =
                  canRestore && customer.salesId == currentUserId;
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
                                    color: AppTheme.primaryColor,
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
                            if (canRestoreThis)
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
