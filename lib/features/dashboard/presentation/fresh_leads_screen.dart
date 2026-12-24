import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/domain/customer_model.dart';
import '../../customers/presentation/add_customer_dialog.dart';
import '../../customers/presentation/customer_details_screen.dart';

class FreshLeadsScreen extends ConsumerStatefulWidget {
  const FreshLeadsScreen({super.key});

  @override
  ConsumerState<FreshLeadsScreen> createState() => _FreshLeadsScreenState();
}

class _FreshLeadsScreenState extends ConsumerState<FreshLeadsScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentAdmin = ref.watch(currentUserProfileProvider).value;
    final allCustomersAsync = ref.watch(adminCustomersProvider);
    final salesList = ref.watch(adminSalesListProvider).value ?? [];
    final salesMap = {for (var s in salesList) s.uid: s.name};

    final currencyFormatter = NumberFormat('#,###');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'العملاء الجدد (Fresh Leads)',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('إضافة عميل جديد وتعيينه'),
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => AddCustomerDialog(adminUser: currentAdmin),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Search Bar
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'بحث في العملاء الجدد بالاسم أو الهاتف...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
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
          ),
          const SizedBox(height: 16),

          // Leads Content
          allCustomersAsync.when(
            data: (customers) {
              final freshLeads = customers
                  .where((c) => c.status == AppConstants.statusFresh)
                  .toList();

              final query = _searchController.text.trim().toLowerCase();
              final filtered = freshLeads.where((c) {
                return query.isEmpty ||
                    c.name.toLowerCase().contains(query) ||
                    c.phone.contains(query) ||
                    (c.projectName?.toLowerCase().contains(query) ?? false);
              }).toList();

              if (filtered.isEmpty) {
                return Card(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(48),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.fiber_new, size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          Text(
                            freshLeads.isEmpty
                                ? 'لا يوجد عملاء جدد حالياً.'
                                : 'لا توجد نتائج مطابقة للبحث.',
                            style: const TextStyle(fontSize: 16, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final lead = filtered[index];
                  final salesName = salesMap[lead.salesId] ?? 'جاري التحديد';

                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CustomerDetailsScreen(customer: lead),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: context.isMobile
                            ? _buildMobileLeadItem(lead, salesName, currencyFormatter)
                            : _buildDesktopLeadItem(lead, salesName, currencyFormatter),
                      ),
                    ),
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('خطأ: $err', style: const TextStyle(color: Colors.red))),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLeadItem(Customer lead, String salesName, NumberFormat currencyFormatter) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Colors.blue.withOpacity(0.12),
              child: const Icon(Icons.fiber_new, color: Colors.blue, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lead.name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    lead.phone,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
        const Divider(height: 18),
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
                '${lead.projectName ?? 'بدون مشروع'} - ${lead.unitName ?? 'بدون وحدة'}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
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
              '${currencyFormatter.format(lead.price)} ${AppConstants.currency}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryColor,
                fontSize: 14,
              ),
            ),
            Row(
              children: [
                Text(
                  DateFormat('yyyy/MM/dd').format(lead.createdAt),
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

  Widget _buildDesktopLeadItem(Customer lead, String salesName, NumberFormat currencyFormatter) {
    return Row(
      children: [
        CircleAvatar(
          backgroundColor: Colors.blue.withOpacity(0.12),
          child: const Icon(Icons.fiber_new, color: Colors.blue),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                lead.name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                lead.phone,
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
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${lead.projectName ?? 'بدون مشروع'} - ${lead.unitName ?? 'بدون وحدة'}',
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
                '${currencyFormatter.format(lead.price)} ${AppConstants.currency}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                DateFormat('yyyy/MM/dd').format(lead.createdAt),
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
              ),
            ],
          ),
        ),
        const Icon(Icons.chevron_left, color: Colors.grey),
      ],
    );
  }
}
