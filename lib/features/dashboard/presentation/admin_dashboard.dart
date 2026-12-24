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
import '../../properties/data/property_repository.dart';
import '../../properties/presentation/properties_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../sales/presentation/admin_sales_screen.dart';
import 'fresh_leads_screen.dart';

class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  int _selectedTab = 0;

  // Customers tab filter state
  final _searchController = TextEditingController();
  String _selectedSalesFilter = 'all';
  String _selectedStatusFilter = 'all';
  String _selectedProjectFilter = 'all';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('خروج')),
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
    final projectsList = ref.watch(projectsProvider).valueOrNull ?? [];

    final salesMap = {for (var s in salesList) s.uid: s.name};

    // Calculate Summary Stats
    final totalSales = salesList.length;
    final totalCustomers = allCustomers.length;
    final freshLeads = allCustomers.where((c) => c.status == AppConstants.statusFresh).length;
    final closedLeads = allCustomers.where((c) => c.status == AppConstants.statusClosed).length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(Icons.admin_panel_settings, color: AppTheme.primaryColor),
              const SizedBox(width: 10),
              const Text('لوحة إدارة الشركة'),
              if (currentAdmin != null && !context.isMobile) ...[
                const SizedBox(width: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _openProfile,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryLight.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      currentAdmin.name.isNotEmpty ? currentAdmin.name : currentAdmin.email,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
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
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3. Tab Body
                  _buildTabContent(
                    salesMap: salesMap,
                    projectsList: projectsList,
                    allCustomers: allCustomers,
                  ),
                ],
              ),
            ),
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
    required List<dynamic> projectsList,
    required List<Customer> allCustomers,
  }) {
    switch (_selectedTab) {
      case 0:
        return _buildCustomersTab(
          salesMap: salesMap,
          projectsList: projectsList,
          customers: allCustomers,
        );
      case 1:
        return const AdminSalesScreen();
      case 2:
        return const FreshLeadsScreen();
      case 3:
        return const PropertiesScreen();
      default:
        return const SizedBox();
    }
  }

  Widget _buildCustomersTab({
    required Map<String, String> salesMap,
    required List<dynamic> projectsList,
    required List<Customer> customers,
  }) {
    final currencyFormatter = NumberFormat('#,###');
    final query = _searchController.text.trim().toLowerCase();

    // Apply multi-field filtering
    final filtered = customers.where((c) {
      final matchesSales = _selectedSalesFilter == 'all' || c.salesId == _selectedSalesFilter;
      final matchesStatus = _selectedStatusFilter == 'all' || c.status == _selectedStatusFilter;
      final matchesProject =
          _selectedProjectFilter == 'all' || c.projectId == _selectedProjectFilter;

      final matchesSearch = query.isEmpty ||
          c.name.toLowerCase().contains(query) ||
          c.phone.contains(query) ||
          (c.projectName?.toLowerCase().contains(query) ?? false) ||
          (salesMap[c.salesId]?.toLowerCase().contains(query) ?? false);

      return matchesSales && matchesStatus && matchesProject && matchesSearch;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header & Add Customer Button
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
        const SizedBox(height: 12),

        // Filter Controls Bar
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 650;
                final double halfWidth = (constraints.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Search Input
                    SizedBox(
                      width: isCompact ? double.infinity : 280,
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
                      width: isCompact ? double.infinity : 200,
                      child: DropdownButtonFormField<String>(
                        value: _selectedSalesFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'مسؤول المبيعات'),
                        items: [
                          const DropdownMenuItem(value: 'all', child: Text('جميع المبيعات')),
                          ...salesMap.entries.map((e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value, overflow: TextOverflow.ellipsis),
                              )),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedSalesFilter = val);
                        },
                      ),
                    ),

                    // Status Filter
                    SizedBox(
                      width: isCompact
                          ? (constraints.maxWidth < 450 ? double.infinity : halfWidth)
                          : 170,
                      child: DropdownButtonFormField<String>(
                        value: _selectedStatusFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'الحالة'),
                        items: [
                          const DropdownMenuItem(value: 'all', child: Text('جميع الحالات')),
                          ...AppConstants.allStatuses.map((st) => DropdownMenuItem(
                                value: st,
                                child: Text(AppConstants.statusLabel(st)),
                              )),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedStatusFilter = val);
                        },
                      ),
                    ),

                    // Project Filter
                    SizedBox(
                      width: isCompact
                          ? (constraints.maxWidth < 450 ? double.infinity : halfWidth)
                          : 190,
                      child: DropdownButtonFormField<String>(
                        value: _selectedProjectFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'المشروع'),
                        items: [
                          const DropdownMenuItem(value: 'all', child: Text('جميع المشاريع')),
                          ...projectsList.map((p) => DropdownMenuItem(
                                value: p.id as String,
                                child: Text(p.name as String, overflow: TextOverflow.ellipsis),
                              )),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedProjectFilter = val);
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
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
              final salesName = salesMap[customer.salesId] ?? 'جاري التحديد';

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
                        ? _buildMobileCustomerItem(customer, salesName, currencyFormatter)
                        : _buildDesktopCustomerItem(customer, salesName, currencyFormatter),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildMobileCustomerItem(Customer customer, String salesName, NumberFormat currencyFormatter) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top line: Avatar, Name, and Status Badge
        Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: AppTheme.primaryColor.withOpacity(0.1),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppConstants.statusColor(customer.status).withOpacity(0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppConstants.statusColor(customer.status).withOpacity(0.4),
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
          ],
        ),
        const Divider(height: 18),
        // Middle line: Sales Rep & Project / Unit
        Row(
          children: [
            Icon(Icons.badge, size: 14, color: Colors.grey.shade700),
            const SizedBox(width: 4),
            Text(
              salesName,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: AppTheme.primaryColor,
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.apartment, size: 14, color: Colors.grey.shade600),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                '${customer.projectName ?? 'بدون مشروع'} - ${customer.unitName ?? 'بدون وحدة'}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Bottom line: Price, Date, and Chevron
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${currencyFormatter.format(customer.price)} ${AppConstants.currency}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
                fontSize: 14,
              ),
            ),
            Row(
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

  Widget _buildDesktopCustomerItem(Customer customer, String salesName, NumberFormat currencyFormatter) {
    return Row(
      children: [
        CircleAvatar(
          backgroundColor: AppTheme.primaryColor.withOpacity(0.1),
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
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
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
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.badge, size: 16, color: Colors.grey.shade700),
                  const SizedBox(width: 6),
                  Text(
                    salesName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${customer.projectName ?? 'بدون مشروع'} - ${customer.unitName ?? 'بدون وحدة'}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${currencyFormatter.format(customer.price)} ${AppConstants.currency}',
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
            color: AppConstants.statusColor(customer.status).withOpacity(0.12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppConstants.statusColor(customer.status).withOpacity(0.4),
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
        const SizedBox(width: 8),
        const Icon(Icons.chevron_left, color: Colors.grey),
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
                  color: color.withOpacity(0.1),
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
