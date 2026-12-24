import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../data/customer_repository.dart';
import '../domain/customer_model.dart';

class CustomerDetailsScreen extends ConsumerStatefulWidget {
  final Customer customer;

  const CustomerDetailsScreen({
    super.key,
    required this.customer,
  });

  @override
  ConsumerState<CustomerDetailsScreen> createState() => _CustomerDetailsScreenState();
}

class _CustomerDetailsScreenState extends ConsumerState<CustomerDetailsScreen> {
  late String _status;
  late TextEditingController _priceController;
  late TextEditingController _notesController;

  bool _isEditing = false;
  bool _isSaving = false;
  String? _salesName;

  @override
  void initState() {
    super.initState();
    _status = widget.customer.status;
    _priceController = TextEditingController(
      text: widget.customer.price.toStringAsFixed(0),
    );
    _notesController = TextEditingController(
      text: widget.customer.notes ?? '',
    );
    _loadSalesName();
  }

  Future<void> _loadSalesName() async {
    final repo = ref.read(customerRepositoryProvider);
    final name = await repo.resolveSalesName(widget.customer.salesId);
    if (mounted) {
      setState(() => _salesName = name);
    }
  }

  @override
  void dispose() {
    _priceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _saveChanges() async {
    final price = double.tryParse(_priceController.text.replaceAll(',', '').trim()) ??
        widget.customer.price;

    setState(() => _isSaving = true);
    try {
      final updated = widget.customer.copyWith(
        status: _status,
        price: price,
        notes: _notesController.text,
      );

      final repo = ref.read(customerRepositoryProvider);
      await repo.updateCustomer(updated);

      if (!mounted) return;
      setState(() => _isEditing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث بيانات العميل بنجاح'),
          backgroundColor: AppTheme.primaryColor,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(AppConstants.msgGenericError),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProfileProvider).value;
    final canEdit = currentUser != null &&
        (currentUser.isAdmin ||
            (currentUser.isSales && widget.customer.salesId == currentUser.uid));

    final dateFormatter = DateFormat('yyyy/MM/dd - hh:mm a');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.customer.name),
          actions: [
            if (canEdit && !_isEditing)
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'تعديل',
                onPressed: () => setState(() => _isEditing = true),
              ),
          ],
        ),
        body: SingleChildScrollView(
          padding: context.screenPadding,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Card(
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: AppTheme.borderColor),
                ),
                child: Padding(
                  padding: context.isMobile ? const EdgeInsets.all(18) : const EdgeInsets.all(32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header: Name & Status Badge
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: AppTheme.primaryColor.withOpacity(0.1),
                            child: const Icon(Icons.person, size: 28, color: AppTheme.primaryColor),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    Text(
                                      widget.customer.name,
                                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppConstants.statusColor(_status).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: AppConstants.statusColor(_status).withValues(alpha: 0.5),
                                        ),
                                      ),
                                      child: Text(
                                        AppConstants.statusLabel(_status),
                                        style: TextStyle(
                                          color: AppConstants.statusColor(_status),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Icon(Icons.phone, size: 16, color: Colors.grey.shade600),
                                    const SizedBox(width: 6),
                                    Text(
                                      widget.customer.phone,
                                      style: TextStyle(
                                        color: Colors.grey.shade800,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 28),

                      // Info Grid
                      Wrap(
                        spacing: 24,
                        runSpacing: 20,
                        children: [
                          _buildDetailItem(
                            context,
                            icon: Icons.email_outlined,
                            label: 'البريد الإلكتروني',
                            value: widget.customer.email?.isNotEmpty == true
                                ? widget.customer.email!
                                : 'غير متوفر',
                          ),
                          _buildDetailItem(
                            context,
                            icon: Icons.badge_outlined,
                            label: 'مسؤول المبيعات',
                            value: _salesName ?? 'جاري التحميل...',
                          ),
                          _buildDetailItem(
                            context,
                            icon: Icons.apartment_outlined,
                            label: 'المشروع',
                            value: widget.customer.projectName ?? 'غير محدد',
                          ),
                          _buildDetailItem(
                            context,
                            icon: Icons.meeting_room_outlined,
                            label: 'الوحدة',
                            value: widget.customer.unitName ?? 'غير محدد',
                          ),
                          _buildDetailItem(
                            context,
                            icon: Icons.calendar_today_outlined,
                            label: 'تاريخ الإضافة',
                            value: dateFormatter.format(widget.customer.createdAt),
                          ),
                        ],
                      ),
                      const Divider(height: 36),

                      // Price Section
                      Text(
                        'السعر المعروض للعميل',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 8),
                      if (_isEditing)
                        TextFormField(
                          controller: _priceController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'السعر',
                            suffixText: AppConstants.currency,
                          ),
                        )
                      else
                        Text(
                          '${NumberFormat('#,###').format(widget.customer.price)} ${AppConstants.currency}',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      const SizedBox(height: 24),

                      // Status Selection (if editing)
                      if (_isEditing) ...[
                        Text(
                          'تغيير حالة العميل',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          value: _status,
                          decoration: const InputDecoration(labelText: 'الحالة'),
                          items: AppConstants.allStatuses
                              .map((st) => DropdownMenuItem(
                                    value: st,
                                    child: Text(AppConstants.statusLabel(st)),
                                  ))
                              .toList(),
                          onChanged: (st) {
                            if (st != null) setState(() => _status = st);
                          },
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Notes Section
                      Text(
                        'الملاحظات',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 8),
                      if (_isEditing)
                        TextFormField(
                          controller: _notesController,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            hintText: 'أدخل الملاحظات هنا...',
                          ),
                        )
                      else
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppTheme.backgroundColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: Text(
                            widget.customer.notes?.isNotEmpty == true
                                ? widget.customer.notes!
                                : 'لا توجد ملاحظات مسجلة.',
                            style: TextStyle(color: Colors.grey.shade700, height: 1.5),
                          ),
                        ),

                      if (_isEditing) ...[
                        const SizedBox(height: 32),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton(
                              onPressed: _isSaving
                                  ? null
                                  : () => setState(() {
                                        _isEditing = false;
                                        _status = widget.customer.status;
                                        _priceController.text =
                                            widget.customer.price.toStringAsFixed(0);
                                        _notesController.text =
                                            widget.customer.notes ?? '';
                                      }),
                              child: const Text('إلغاء'),
                            ),
                            const SizedBox(width: 12),
                            ElevatedButton(
                              onPressed: _isSaving ? null : _saveChanges,
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('حفظ التعديلات'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    return SizedBox(
      width: context.isMobile ? double.infinity : 280,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppTheme.primaryColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
