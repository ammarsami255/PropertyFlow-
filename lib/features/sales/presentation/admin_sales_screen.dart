import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_model.dart';
import '../../customers/data/customer_repository.dart';

class AdminSalesScreen extends ConsumerStatefulWidget {
  const AdminSalesScreen({super.key});

  @override
  ConsumerState<AdminSalesScreen> createState() => _AdminSalesScreenState();
}

class _AdminSalesScreenState extends ConsumerState<AdminSalesScreen> {
  Future<void> _openAddSalesDialog() async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool isSubmitting = false;
    String? errorMsg;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.person_add_alt, color: AppTheme.primaryColor),
                SizedBox(width: 8),
                Text('إضافة مسؤول مبيعات جديد'),
              ],
            ),
            content: ConstrainedBox(
              constraints: ResponsiveUtils.getDialogConstraints(context, maxWidth: 460),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (errorMsg != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Text(
                          errorMsg!,
                          style: TextStyle(color: Colors.red.shade800, fontSize: 13),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'الاسم الكامل *'),
                      validator: (v) => v?.trim().isEmpty == true ? AppConstants.msgRequiredField : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: emailCtrl,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'البريد الإلكتروني *'),
                      validator: (v) => v?.trim().isEmpty == true ? AppConstants.msgRequiredField : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: passCtrl,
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
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        final currentAdmin = ref.read(currentUserProfileProvider).value;
                        if (currentAdmin == null) return;

                        setDialogState(() {
                          isSubmitting = true;
                          errorMsg = null;
                        });

                        try {
                          final authRepo = ref.read(authRepositoryProvider);
                          await authRepo.createSalesEmployee(
                            adminCompanyId: currentAdmin.companyId,
                            name: nameCtrl.text,
                            email: emailCtrl.text,
                            password: passCtrl.text,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تمت إضافة مسؤول المبيعات بنجاح'),
                                backgroundColor: AppTheme.primaryColor,
                              ),
                            );
                          }
                        } catch (e) {
                          setDialogState(() {
                            errorMsg = 'تعذر إنشاء الحساب: $e';
                            isSubmitting = false;
                          });
                        }
                      },
                child: isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('إضافة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleStatus(AppUser sales) async {
    final newStatus = !sales.isActive;
    final actionText = newStatus ? 'تفعيل' : 'تعطيل';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('$actionText حساب الموظف'),
          content: Text(
            newStatus
                ? 'هل تريد تفعيل حساب ${sales.name} والسماح له بالدخول للنظام؟'
                : 'هل تريد تعطيل حساب ${sales.name}؟ لن يتمكن من تسجيل الدخول أو الوصول إلى بيانات العملاء.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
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

    if (confirmed == true) {
      final authRepo = ref.read(authRepositoryProvider);
      await authRepo.toggleSalesActiveStatus(
        salesUid: sales.uid,
        isActive: newStatus,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم $actionText حساب ${sales.name} بنجاح'),
            backgroundColor: newStatus ? AppTheme.primaryColor : Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final salesListAsync = ref.watch(adminSalesListProvider);
    final allCustomersAsync = ref.watch(adminCustomersProvider);

    final customers = allCustomersAsync.value ?? [];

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
                    final assignedCount =
                        customers.where((c) => c.salesId == sales.uid).length;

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
                                      ? AppTheme.primaryColor.withOpacity(0.1)
                                      : Colors.red.shade50,
                                  child: Icon(
                                    Icons.person,
                                    color: sales.isActive ? AppTheme.primaryColor : Colors.red,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    sales.name.isNotEmpty ? sales.name : 'بدون اسم',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: sales.isActive
                                        ? Colors.green.withOpacity(0.1)
                                        : Colors.red.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: sales.isActive ? Colors.green : Colors.red,
                                    ),
                                  ),
                                  child: Text(
                                    sales.isActive ? 'نشط' : 'معطل',
                                    style: TextStyle(
                                      color: sales.isActive ? Colors.green.shade800 : Colors.red.shade800,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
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
                                Text(
                                  'العملاء المسندون: $assignedCount',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Colors.blueGrey.shade700,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: sales.isActive ? Colors.red.shade50 : Colors.green.shade50,
                                foregroundColor: sales.isActive ? Colors.red.shade800 : Colors.green.shade800,
                                side: BorderSide(
                                  color: sales.isActive ? Colors.red.shade200 : Colors.green.shade200,
                                ),
                              ),
                              onPressed: () => _toggleStatus(sales),
                              child: Text(sales.isActive ? 'تعطيل الحساب' : 'تفعيل الحساب'),
                            ),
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
                    final assignedCount =
                        customers.where((c) => c.salesId == sales.uid).length;

                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: sales.isActive
                            ? AppTheme.primaryColor.withOpacity(0.1)
                            : Colors.red.shade50,
                        child: Icon(
                          Icons.person,
                          color: sales.isActive ? AppTheme.primaryColor : Colors.red,
                        ),
                      ),
                      title: Row(
                        children: [
                          Text(
                            sales.name.isNotEmpty ? sales.name : 'بدون اسم',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: sales.isActive
                                  ? Colors.green.withOpacity(0.1)
                                  : Colors.red.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: sales.isActive ? Colors.green : Colors.red,
                              ),
                            ),
                            child: Text(
                              sales.isActive ? 'نشط' : 'معطل',
                              style: TextStyle(
                                color: sales.isActive ? Colors.green.shade800 : Colors.red.shade800,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Text(sales.email, textDirection: TextDirection.ltr),
                            const SizedBox(width: 24),
                            Text(
                              'العملاء المسندون: $assignedCount',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Colors.blueGrey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      trailing: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: sales.isActive ? Colors.red.shade50 : Colors.green.shade50,
                          foregroundColor: sales.isActive ? Colors.red.shade800 : Colors.green.shade800,
                          side: BorderSide(
                            color: sales.isActive ? Colors.red.shade200 : Colors.green.shade200,
                          ),
                        ),
                        onPressed: () => _toggleStatus(sales),
                        child: Text(sales.isActive ? 'تعطيل الحساب' : 'تفعيل الحساب'),
                      ),
                    );
                  },
                ),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('خطأ: $e', style: const TextStyle(color: Colors.red))),
          ),
        ],
      ),
    );
  }
}
