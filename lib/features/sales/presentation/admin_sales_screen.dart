import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_model.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/domain/customer_model.dart';
import '../../customers/presentation/widgets/reassign_lead_dialog.dart';

class AdminSalesScreen extends ConsumerStatefulWidget {
  const AdminSalesScreen({super.key});

  @override
  ConsumerState<AdminSalesScreen> createState() => _AdminSalesScreenState();
}

class _AdminSalesScreenState extends ConsumerState<AdminSalesScreen> {
  bool get _isAuthorizedAdmin {
    final currentAdmin = ref.read(currentUserProfileProvider).valueOrNull;
    return currentAdmin != null &&
        currentAdmin.isActive &&
        currentAdmin.isAdmin;
  }

  String _displayName(AppUser sales) {
    final name = sales.name.trim();
    if (name.isNotEmpty) return name;
    final email = sales.email.trim();
    return email.isNotEmpty ? email : AppConstants.msgUnknownEmployee;
  }

  String _friendlyError(Object e) {
    if (e is FormatException) return e.message;
    if (e is FirebaseException) {
      if (e.code == 'permission-denied') {
        return 'ليس لديك صلاحية تنفيذ هذا الإجراء أو تم إيقاف حسابك.';
      }
      if (e.code == 'unavailable') {
        return 'تعذر الاتصال بالخادم حالياً، يرجى المحاولة مرة أخرى.';
      }
      return e.message ?? AppConstants.msgGenericError;
    }
    return AppConstants.msgGenericError;
  }

  Future<void> _openAddSalesDialog() async {
    if (!_isAuthorizedAdmin) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('هذا الإجراء متاح فقط لمسؤول النظام النشط.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AddSalesDialog(),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت إضافة مسؤول المبيعات بنجاح'),
          backgroundColor: AppTheme.primaryColor,
        ),
      );
    }
  }

  Future<void> _openReassignForRep(
    AppUser sales,
    List<Customer> assignedCustomers,
  ) async {
    if (!_isAuthorizedAdmin || assignedCustomers.isEmpty) return;
    await showDialog<bool>(
      context: context,
      builder: (_) => ReassignLeadDialog(
        customers: assignedCustomers,
        excludeSalesId: sales.uid,
      ),
    );
  }

  Future<void> _toggleStatus(
    AppUser sales,
    List<Customer> assignedCustomers,
  ) async {
    final currentAdmin = ref.read(currentUserProfileProvider).valueOrNull;
    if (currentAdmin == null || !currentAdmin.isActive || !currentAdmin.isAdmin) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ليس لديك صلاحية تنفيذ هذا الإجراء.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (sales.uid == currentAdmin.uid || !sales.isSales) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(AppConstants.msgCannotToggleSelfOrAdmin),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final newStatus = !sales.isActive;
    final actionText = newStatus ? 'تفعيل' : 'تعطيل';
    final displayName = _displayName(sales);
    final assignedCount = assignedCustomers.length;
    final activeFollowUpCount =
        assignedCustomers.where((c) => c.hasFollowUp).length;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('$actionText حساب الموظف'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                newStatus
                    ? 'هل تريد تفعيل حساب $displayName والسماح له بالدخول للنظام؟'
                    : 'هل تريد تعطيل حساب $displayName؟ لن يتمكن من تسجيل الدخول أو الوصول إلى بيانات العملاء.',
              ),
              if (!newStatus && assignedCount > 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.shade300),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.orange.shade800,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'تنبيه: لديه $assignedCount عميل و $activeFollowUpCount متابعة مجدولة. يُنصح بنقل العملاء إلى موظف نشط بعد التعطيل حتى لا تتوقف متابعتهم.',
                          style: TextStyle(
                            color: Colors.orange.shade900,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: newStatus ? AppTheme.primaryColor : Colors.red,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(actionText),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    try {
      final authRepo = ref.read(authRepositoryProvider);
      await authRepo.toggleSalesActiveStatus(
        salesUid: sales.uid,
        isActive: newStatus,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم $actionText حساب $displayName بنجاح'),
          backgroundColor: newStatus ? AppTheme.primaryColor : Colors.red,
        ),
      );

      // [SEC-13]: Prompt immediate reassignment after disabling a rep with assigned leads
      if (!newStatus && assignedCount > 0) {
        final shouldReassign = await showDialog<bool>(
          context: context,
          builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.swap_horiz, color: AppTheme.primaryColor),
                  SizedBox(width: 8),
                  Expanded(child: Text('نقل العملاء المسندين')),
                ],
              ),
              content: Text(
                'تم تعطيل حساب $displayName، ولا يزال لديه $assignedCount عميل و $activeFollowUpCount متابعة مجدولة.\nهل ترغب في نقلهم إلى مسؤول مبيعات آخر الآن؟',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('لاحقاً'),
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: const Text('نقل العملاء الآن'),
                  onPressed: () => Navigator.pop(ctx, true),
                ),
              ],
            ),
          ),
        );

        if (shouldReassign == true && mounted) {
          final latestCustomers =
              ref.read(adminCustomersProvider).valueOrNull;
          final toReassign = latestCustomers != null
              ? latestCustomers
                  .where((c) => !c.isArchived && c.salesId == sales.uid)
                  .toList()
              : assignedCustomers;
          if (toReassign.isNotEmpty) {
            await _openReassignForRep(sales, toReassign);
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر $actionText الحساب: ${_friendlyError(e)}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentAdmin = ref.watch(currentUserProfileProvider).valueOrNull;
    final canAdminManage =
        currentAdmin != null && currentAdmin.isActive && currentAdmin.isAdmin;
    final salesListAsync = ref.watch(adminSalesListProvider);
    final allCustomersAsync = ref.watch(adminCustomersProvider);

    final customers = allCustomersAsync.valueOrNull ?? [];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Bar
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'فريق المبيعات',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              if (canAdminManage)
                ElevatedButton.icon(
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('إضافة مسؤول مبيعات'),
                  onPressed: _openAddSalesDialog,
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Content
          salesListAsync.when(
            data: (salesList) {
              if (salesList.isEmpty) {
                return Card(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(48),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.people_outline, size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          const Text(
                            'لا يوجد موظفو مبيعات مسجلين في الشركة حتى الآن.',
                            style: TextStyle(fontSize: 16, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              if (context.isMobile) {
                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: salesList.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final sales = salesList[index];
                    final repAll =
                        customers.where((c) => c.salesId == sales.uid).toList();
                    final assignedCustomers =
                        repAll.where((c) => !c.isArchived).toList();
                    final archivedCount =
                        repAll.length - assignedCustomers.length;
                    final assignedCount = assignedCustomers.length;
                    final activeFollowUpCount =
                        assignedCustomers.where((c) => c.hasFollowUp).length;
                    final displayName = _displayName(sales);

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: sales.isActive
                                      ? AppTheme.primaryColor.withValues(alpha: 0.1)
                                      : Colors.red.shade50,
                                  child: Icon(
                                    Icons.person,
                                    color: sales.isActive ? AppTheme.primaryColor : Colors.red,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _buildStatusBadge(sales.isActive),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  sales.email,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 2,
                                  children: [
                                    Text(
                                      activeFollowUpCount > 0
                                          ? 'العملاء: $assignedCount • متابعات: $activeFollowUpCount'
                                          : 'العملاء المسندون: $assignedCount',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: Colors.blueGrey.shade700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    if (archivedCount > 0)
                                      Text(
                                        '(+ $archivedCount مؤرشف)',
                                        style: TextStyle(
                                          color: Colors.brown.shade600,
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            if (canAdminManage) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (assignedCount > 0)
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppTheme.primaryColor,
                                        side: const BorderSide(
                                          color: AppTheme.primaryColor,
                                        ),
                                      ),
                                      icon: const Icon(Icons.swap_horiz, size: 18),
                                      label: const Text('نقل العملاء'),
                                      onPressed: () => _openReassignForRep(
                                        sales,
                                        assignedCustomers,
                                      ),
                                    ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: sales.isActive
                                          ? Colors.red.shade50
                                          : Colors.green.shade50,
                                      foregroundColor: sales.isActive
                                          ? Colors.red.shade800
                                          : Colors.green.shade800,
                                      side: BorderSide(
                                        color: sales.isActive
                                            ? Colors.red.shade200
                                            : Colors.green.shade200,
                                      ),
                                    ),
                                    onPressed: () =>
                                        _toggleStatus(sales, assignedCustomers),
                                    child: Text(
                                      sales.isActive ? 'تعطيل الحساب' : 'تفعيل الحساب',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              }

              return Card(
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: salesList.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (context, index) {
                    final sales = salesList[index];
                    final repAll =
                        customers.where((c) => c.salesId == sales.uid).toList();
                    final assignedCustomers =
                        repAll.where((c) => !c.isArchived).toList();
                    final archivedCount =
                        repAll.length - assignedCustomers.length;
                    final assignedCount = assignedCustomers.length;
                    final activeFollowUpCount =
                        assignedCustomers.where((c) => c.hasFollowUp).length;
                    final displayName = _displayName(sales);

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: sales.isActive
                                ? AppTheme.primaryColor.withValues(alpha: 0.1)
                                : Colors.red.shade50,
                            child: Icon(
                              Icons.person,
                              color: sales.isActive ? AppTheme.primaryColor : Colors.red,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 10,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      displayName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    _buildStatusBadge(sales.isActive),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 20,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      sales.email,
                                      textDirection: TextDirection.ltr,
                                      style: TextStyle(color: Colors.grey.shade700),
                                    ),
                                    Text(
                                      'العملاء المسندون: $assignedCount',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: Colors.blueGrey.shade700,
                                      ),
                                    ),
                                    if (activeFollowUpCount > 0)
                                      Text(
                                        'متابعات مجدولة: $activeFollowUpCount',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: Colors.orange.shade800,
                                        ),
                                      ),
                                    if (archivedCount > 0)
                                      Text(
                                        '(+ $archivedCount مؤرشف)',
                                        style: TextStyle(
                                          color: Colors.brown.shade600,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (canAdminManage) ...[
                            const SizedBox(width: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (assignedCount > 0)
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.primaryColor,
                                      side: const BorderSide(
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                    icon: const Icon(Icons.swap_horiz, size: 18),
                                    label: const Text('نقل العملاء'),
                                    onPressed: () => _openReassignForRep(
                                      sales,
                                      assignedCustomers,
                                    ),
                                  ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: sales.isActive
                                        ? Colors.red.shade50
                                        : Colors.green.shade50,
                                    foregroundColor: sales.isActive
                                        ? Colors.red.shade800
                                        : Colors.green.shade800,
                                    side: BorderSide(
                                      color: sales.isActive
                                          ? Colors.red.shade200
                                          : Colors.green.shade200,
                                    ),
                                  ),
                                  onPressed: () =>
                                      _toggleStatus(sales, assignedCustomers),
                                  child: Text(
                                    sales.isActive ? 'تعطيل الحساب' : 'تفعيل الحساب',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Text('خطأ: $e', style: const TextStyle(color: Colors.red)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(bool isActive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isActive
            ? Colors.green.withValues(alpha: 0.1)
            : Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive ? Colors.green : Colors.red,
        ),
      ),
      child: Text(
        isActive ? 'نشط' : 'معطل',
        style: TextStyle(
          color: isActive ? Colors.green.shade800 : Colors.red.shade800,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _AddSalesDialog extends ConsumerStatefulWidget {
  const _AddSalesDialog();

  @override
  ConsumerState<_AddSalesDialog> createState() => _AddSalesDialogState();
}

class _AddSalesDialogState extends ConsumerState<_AddSalesDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMsg;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final currentAdmin = ref.read(currentUserProfileProvider).valueOrNull;
    if (currentAdmin == null || !currentAdmin.isActive || !currentAdmin.isAdmin) {
      setState(() {
        _errorMsg = 'هذا الإجراء متاح فقط لمسؤول النظام النشط.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMsg = null;
    });

    try {
      final authRepo = ref.read(authRepositoryProvider);
      await authRepo.createSalesEmployee(
        adminCompanyId: currentAdmin.companyId,
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on FirebaseException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMsg = e.code == 'permission-denied'
            ? 'ليس لديك صلاحية إضافة موظف مبيعات.'
            : 'تعذر إنشاء الحساب: ${e.message ?? AppConstants.msgGenericError}';
        _isSubmitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMsg = 'تعذر إنشاء الحساب: $e';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.person_add_alt, color: AppTheme.primaryColor),
            SizedBox(width: 8),
            Expanded(child: Text('إضافة مسؤول مبيعات جديد')),
          ],
        ),
        content: ConstrainedBox(
          constraints: ResponsiveUtils.getDialogConstraints(context, maxWidth: 460),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_errorMsg != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Text(
                        _errorMsg!,
                        style: TextStyle(color: Colors.red.shade800, fontSize: 13),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _nameCtrl,
                    maxLength: AppConstants.maxNameLength,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(AppConstants.maxNameLength),
                    ],
                    decoration: const InputDecoration(labelText: 'الاسم الكامل *'),
                    validator: (v) {
                      final trimmed = v?.trim() ?? '';
                      if (trimmed.isEmpty) return AppConstants.msgRequiredField;
                      if (trimmed.length > AppConstants.maxNameLength) {
                        return AppConstants.msgTextTooLong;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _emailCtrl,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.emailAddress,
                    maxLength: AppConstants.maxEmailLength,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(AppConstants.maxEmailLength),
                    ],
                    decoration: const InputDecoration(labelText: 'البريد الإلكتروني *'),
                    validator: (v) {
                      final trimmed = v?.trim() ?? '';
                      if (trimmed.isEmpty) return AppConstants.msgRequiredField;
                      if (!trimmed.contains('@') || !trimmed.contains('.')) {
                        return 'من فضلك أدخل بريداً إلكترونياً صالحاً';
                      }
                      if (trimmed.length > AppConstants.maxEmailLength) {
                        return AppConstants.msgTextTooLong;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passCtrl,
                    textDirection: TextDirection.ltr,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'كلمة المرور المؤقتة *'),
                    validator: (v) {
                      if (v == null || v.isEmpty) return AppConstants.msgRequiredField;
                      if (v.length < 6) return 'كلمة المرور يجب أن تكون 6 خانات على الأقل';
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSubmitting ? null : () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('إضافة'),
          ),
        ],
      ),
    );
  }
}
