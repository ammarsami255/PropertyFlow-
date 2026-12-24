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
import '../../profile/presentation/profile_screen.dart';

class SalesDashboard extends ConsumerStatefulWidget {
  const SalesDashboard({super.key});

  @override
  ConsumerState<SalesDashboard> createState() => _SalesDashboardState();
}

class _SalesDashboardState extends ConsumerState<SalesDashboard> {
  final _searchController = TextEditingController();
  String _selectedStatusFilter = 'all';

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
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('هل أنت متأكد من رغبتك في تسجيل الخروج؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('خروج')),
        ],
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
      if (user != null && !user.isActive) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          await ref.read(authRepositoryProvider).signOut();
          if (!mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const LoginScreen()),
            (route) => false,
          );
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(AppConstants.msgAccountDisabled),
              backgroundColor: Colors.red,
            ),
          );
        });
      }
    });

    final currentUser = userAsync.value;
    final customersAsync = ref.watch(salesCustomersProvider);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(Icons.business_center, color: AppTheme.primaryColor),
              const SizedBox(width: 8),
              const Text('لوحة تحكم المبيعات'),
              if (currentUser != null && !context.isMobile) ...[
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
                      currentUser.name,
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
        body: customersAsync.when(
          data: (customers) {
            final total = customers.length;
            final fresh = customers.where((c) => c.status == AppConstants.statusFresh).length;
            final followUp = customers.where((c) => c.status == AppConstants.statusFollowUp).length;
            final closed = customers.where((c) => c.status == AppConstants.statusClosed).length;

            // Apply search & status filter
            final query = _searchController.text.trim().toLowerCase();
            final filtered = customers.where((c) {
              final matchesStatus = _selectedStatusFilter == 'all' || c.status == _selectedStatusFilter;
              final matchesSearch = query.isEmpty ||
                  c.name.toLowerCase().contains(query) ||
                  c.phone.contains(query) ||
                  (c.projectName?.toLowerCase().contains(query) ?? false);
              return matchesStatus && matchesSearch;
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
                      _buildStatsRow(total: total, fresh: fresh, followUp: followUp, closed: closed),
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
                              return isCompact
                                  ? Column(
                                      children: [
                                        TextField(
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
                                        const SizedBox(height: 12),
                                        DropdownButtonFormField<String>(
                                          value: _selectedStatusFilter,
                                          isExpanded: true,
                                          decoration: const InputDecoration(
                                            labelText: 'تصفية حسب الحالة',
                                            prefixIcon: Icon(Icons.filter_list, size: 20),
                                          ),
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
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        // Search Field
                                        Expanded(
                                          flex: 2,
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
                                        const SizedBox(width: 16),
                                        // Status Filter Dropdown
                                        Expanded(
                                          flex: 1,
                                          child: DropdownButtonFormField<String>(
                                            value: _selectedStatusFilter,
                                            decoration: const InputDecoration(
                                              labelText: 'تصفية حسب الحالة',
                                              prefixIcon: Icon(Icons.filter_list, size: 20),
                                            ),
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
                            return _buildCustomerCard(context, customer);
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

  Widget _buildCustomerCard(BuildContext context, Customer customer) {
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
              ? _buildMobileCustomerItem(customer, currencyFormatter)
              : _buildDesktopCustomerItem(customer, currencyFormatter),
        ),
      ),
    );
  }

  Widget _buildMobileCustomerItem(Customer customer, NumberFormat currencyFormatter) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${currencyFormatter.format(customer.price)} ${AppConstants.currency}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryColor,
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

  Widget _buildDesktopCustomerItem(Customer customer, NumberFormat currencyFormatter) {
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
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                customer.projectName ?? 'بدون مشروع',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                customer.unitName ?? 'بدون وحدة',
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
              Text(
                '${currencyFormatter.format(customer.price)} ${AppConstants.currency}',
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
        const SizedBox(width: 8),
        const Icon(Icons.chevron_left, color: Colors.grey),
      ],
    );
  }
}
