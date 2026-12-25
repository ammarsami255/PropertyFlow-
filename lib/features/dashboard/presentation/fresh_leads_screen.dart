import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../core/widgets/whatsapp_logo_icon.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_model.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/domain/customer_model.dart';
import '../../customers/presentation/add_customer_dialog.dart';
import '../../customers/presentation/customer_details_screen.dart';
import '../../customers/presentation/widgets/customer_contact_actions.dart';
import '../../customers/presentation/widgets/reassign_lead_dialog.dart';

class FreshLeadsScreen extends ConsumerStatefulWidget {
  const FreshLeadsScreen({super.key});

  @override
  ConsumerState<FreshLeadsScreen> createState() => _FreshLeadsScreenState();
}

class _FreshLeadsScreenState extends ConsumerState<FreshLeadsScreen> {
  final _searchController = TextEditingController();
  String _selectedLeadSourceFilter = 'all';

  // Admin bulk reassign selection state
  bool _isSelectionMode = false;
  final Set<String> _selectedLeadIds = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatUserLabel(AppUser user) {
    final name = user.name.trim();
    final email = user.email.trim();
    final base = name.isNotEmpty
        ? name
        : (email.isNotEmpty ? email : AppConstants.msgUnknownEmployee);
    return user.isActive ? base : '$base (معطل)';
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
        _selectedLeadIds.clear();
        _isSelectionMode = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentAdmin = ref.watch(currentUserProfileProvider).valueOrNull;
    final allCustomersAsync = ref.watch(adminCustomersProvider);
    final salesList = ref.watch(adminSalesListProvider).valueOrNull ?? [];

    final canReassign =
        currentAdmin != null && currentAdmin.isActive && currentAdmin.isAdmin;

    final Map<String, String> salesMap = {};
    if (currentAdmin != null) {
      salesMap[currentAdmin.uid] = _formatUserLabel(currentAdmin);
    }
    for (final s in salesList) {
      salesMap[s.uid] = _formatUserLabel(s);
    }

    // [SEC-16]: Guard dropdown value membership
    final effectiveLeadSourceFilter = _selectedLeadSourceFilter == 'all' ||
            AppConstants.allLeadSources.contains(_selectedLeadSourceFilter)
        ? _selectedLeadSourceFilter
        : 'all';

    final currencyFormatter = NumberFormat('#,###');
    final now = DateTime.now();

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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canReassign)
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
                            _selectedLeadIds.clear();
                          }
                        });
                      },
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
            ],
          ),
          const SizedBox(height: 16),

          // Search & Lead Source Filter Bar
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 600;
                  final searchField = TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'بحث في العملاء الجدد بالاسم أو الهاتف...',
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
                  );

                  final sourceDropdown = DropdownButtonFormField<String>(
                    value: effectiveLeadSourceFilter,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'مصدر العميل',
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
                  );

                  if (isCompact) {
                    return Column(
                      children: [
                        searchField,
                        const SizedBox(height: 12),
                        sourceDropdown,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(flex: 2, child: searchField),
                      const SizedBox(width: 12),
                      Expanded(flex: 1, child: sourceDropdown),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Leads Content
          allCustomersAsync.when(
            data: (customers) {
              final freshLeads = customers
                  .where(
                    (c) => !c.isArchived && c.status == AppConstants.statusFresh,
                  )
                  .toList();

              final query = _searchController.text.trim().toLowerCase();
              final filtered = freshLeads.where((c) {
                final matchesSource = effectiveLeadSourceFilter == 'all' ||
                    c.leadSource == effectiveLeadSourceFilter;
                final matchesQuery = query.isEmpty ||
                    c.name.toLowerCase().contains(query) ||
                    c.phone.contains(query) ||
                    (c.projectName?.toLowerCase().contains(query) ?? false) ||
                    (salesMap[c.salesId]?.toLowerCase().contains(query) ?? false);
                return matchesSource && matchesQuery;
              }).toList();

              final selectedLeads = freshLeads
                  .where((c) => _selectedLeadIds.contains(c.id))
                  .toList();
              final filteredIds = filtered.map((c) => c.id).toSet();
              final allFilteredSelected = filtered.isNotEmpty &&
                  filteredIds.every(_selectedLeadIds.contains);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (canReassign && _isSelectionMode) ...[
                    Card(
                      color: AppTheme.primaryColor.withValues(alpha: 0.06),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: AppTheme.primaryColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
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
                                  'المحدد: ${selectedLeads.length}',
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
                                              _selectedLeadIds.removeAll(filteredIds);
                                            } else {
                                              _selectedLeadIds.addAll(filteredIds);
                                            }
                                          });
                                        },
                                ),
                                if (_selectedLeadIds.isNotEmpty)
                                  TextButton(
                                    onPressed: () {
                                      setState(() => _selectedLeadIds.clear());
                                    },
                                    child: const Text('مسح التحديد'),
                                  ),
                              ],
                            ),
                            ElevatedButton.icon(
                              icon: const Icon(Icons.swap_horiz, size: 18),
                              label: Text('نقل المحدد (${selectedLeads.length})'),
                              onPressed: selectedLeads.isEmpty
                                  ? null
                                  : () => _openReassignDialog(
                                        customers: selectedLeads,
                                        clearSelectionOnSuccess: true,
                                      ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (filtered.isEmpty)
                    Card(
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
                                    : 'لا توجد نتائج مطابقة للبحث أو التصفية.',
                                style: const TextStyle(fontSize: 16, color: Colors.grey),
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
                        final lead = filtered[index];
                        final salesName =
                            salesMap[lead.salesId] ?? AppConstants.msgUnknownEmployee;
                        final isSelected = _selectedLeadIds.contains(lead.id);

                        void toggleSelection() {
                          setState(() {
                            if (isSelected) {
                              _selectedLeadIds.remove(lead.id);
                            } else {
                              _selectedLeadIds.add(lead.id);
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
                                  ? _buildMobileLeadItem(
                                      lead,
                                      salesName,
                                      currencyFormatter,
                                      now: now,
                                      canReassign: canReassign,
                                      isSelectionMode: canReassign && _isSelectionMode,
                                      isSelected: isSelected,
                                      onToggleSelection: toggleSelection,
                                    )
                                  : _buildDesktopLeadItem(
                                      lead,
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
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(
              child: Text('خطأ: $err', style: const TextStyle(color: Colors.red)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadges(Customer lead, DateTime now) {
    final badges = <Widget>[];

    if (lead.leadSource != null) {
      final src = lead.leadSource!;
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

    if (lead.hasFollowUp) {
      final dueLocal = lead.nextFollowUpAt!.toLocal();
      final isOverdue = lead.isFollowUpOverdueAt(now);
      final isToday = lead.isFollowUpDueTodayAt(now);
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
      final tooltip = lead.followUpType != null
          ? '${AppConstants.followUpTypeLabel(lead.followUpType!)} - ${DateFormat('yyyy/MM/dd HH:mm').format(dueLocal)}'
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

  Widget _buildMobileLeadItem(
    Customer lead,
    String salesName,
    NumberFormat currencyFormatter, {
    required DateTime now,
    required bool canReassign,
    required bool isSelectionMode,
    required bool isSelected,
    required VoidCallback onToggleSelection,
  }) {
    final badges = _buildBadges(lead, now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                backgroundColor: Colors.blue.withValues(alpha: 0.12),
                child: const Icon(Icons.fiber_new, color: Colors.blue, size: 20),
              ),
              const SizedBox(width: 12),
            ],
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
                '${lead.projectName ?? 'بدون مشروع'} - ${lead.unitName ?? 'بدون وحدة'}',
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
            customer: lead,
            compact: true,
            canLogActivity: canReassign,
          ),
        ],
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                '${currencyFormatter.format(lead.price)} ${AppConstants.currency}',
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
                if (canReassign && !isSelectionMode)
                  IconButton(
                    icon: const Icon(Icons.swap_horiz, size: 20),
                    tooltip: 'نقل العميل',
                    color: AppTheme.primaryColor,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _openReassignDialog(
                      customers: [lead],
                      excludeSalesId: lead.salesId,
                    ),
                  ),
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

  Widget _buildDesktopLeadItem(
    Customer lead,
    String salesName,
    NumberFormat currencyFormatter, {
    required DateTime now,
    required bool canReassign,
    required bool isSelectionMode,
    required bool isSelected,
    required VoidCallback onToggleSelection,
  }) {
    final badges = _buildBadges(lead, now);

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
                backgroundColor: Colors.blue.withValues(alpha: 0.12),
                child: const Icon(Icons.fiber_new, color: Colors.blue),
              ),
              const SizedBox(width: 16),
            ],
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lead.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${lead.projectName ?? 'بدون مشروع'} - ${lead.unitName ?? 'بدون وحدة'}',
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
                    '${currencyFormatter.format(lead.price)} ${AppConstants.currency}',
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
                    DateFormat('yyyy/MM/dd').format(lead.createdAt),
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (!isSelectionMode) ...[
              const SizedBox(width: 4),
              CustomerContactActions(
                customer: lead,
                compact: true,
                canLogActivity: canReassign,
              ),
            ],
            if (canReassign && !isSelectionMode)
              IconButton(
                icon: const Icon(Icons.swap_horiz, size: 20),
                tooltip: 'نقل العميل',
                color: AppTheme.primaryColor,
                onPressed: () => _openReassignDialog(
                  customers: [lead],
                  excludeSalesId: lead.salesId,
                ),
              ),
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
