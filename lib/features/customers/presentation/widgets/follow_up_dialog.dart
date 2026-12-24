import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_utils.dart';
import '../../../auth/data/auth_repository.dart';
import '../../data/customer_repository.dart';
import '../../domain/customer_model.dart';

/// Dialog for scheduling or editing a customer's next follow-up.
class FollowUpDialog extends ConsumerStatefulWidget {
  final Customer customer;

  const FollowUpDialog({
    super.key,
    required this.customer,
  });

  @override
  ConsumerState<FollowUpDialog> createState() => _FollowUpDialogState();
}

class _FollowUpDialogState extends ConsumerState<FollowUpDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _noteController;

  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  late String _selectedType;

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final existingDate = widget.customer.nextFollowUpAt?.toLocal();
    if (existingDate != null) {
      _selectedDate = DateTime(
        existingDate.year,
        existingDate.month,
        existingDate.day,
      );
      _selectedTime = TimeOfDay(
        hour: existingDate.hour,
        minute: existingDate.minute,
      );
    } else {
      final now = DateTime.now();
      if (now.hour < 21) {
        _selectedDate = DateTime(now.year, now.month, now.day);
        _selectedTime = TimeOfDay(hour: now.hour + 1, minute: 0);
      } else {
        final tomorrow = now.add(const Duration(days: 1));
        _selectedDate = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
        _selectedTime = const TimeOfDay(hour: 10, minute: 0);
      }
    }

    final existingType = widget.customer.followUpType;
    _selectedType = (existingType != null &&
            AppConstants.allFollowUpTypes.contains(existingType))
        ? existingType
        : AppConstants.followUpCall;

    _noteController = TextEditingController(
      text: widget.customer.followUpNote ?? '',
    );
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  DateTime get _combinedDateTime => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final firstDate =
        _selectedDate.isBefore(today) ? _selectedDate : today;
    final lastDate = DateTime(now.year + 5, 12, 31);

    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isAfter(lastDate) ? lastDate : _selectedDate,
      firstDate: firstDate,
      lastDate: lastDate,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
        _errorMessage = null;
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedTime = picked;
        _errorMessage = null;
      });
    }
  }

  String _formatTime(TimeOfDay time) {
    final dummy = DateTime(2000, 1, 1, time.hour, time.minute);
    return DateFormat('hh:mm a').format(dummy);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = ref.read(currentUserProfileProvider).value;
    if (currentUser == null || !currentUser.isActive) {
      setState(() => _errorMessage = AppConstants.msgAccountDisabled);
      return;
    }

    if (!currentUser.isAdmin &&
        widget.customer.salesId != currentUser.uid) {
      setState(() => _errorMessage = AppConstants.msgLeadReassignedAway);
      return;
    }

    final scheduledAt = _combinedDateTime;
    final now = DateTime.now();
    final maxAllowed = DateTime(now.year + 5, 12, 31, 23, 59);
    if (scheduledAt.isAfter(maxAllowed)) {
      setState(() => _errorMessage = AppConstants.msgInvalidFollowUpDate);
      return;
    }

    final actorName = currentUser.name.trim().isNotEmpty
        ? currentUser.name.trim()
        : currentUser.email.trim();

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(customerRepositoryProvider).scheduleFollowUp(
            customer: widget.customer,
            nextFollowUpAt: scheduledAt,
            followUpType: _selectedType,
            followUpNote: _noteController.text,
            actorId: currentUser.uid,
            actorName: actorName,
          );

      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.customer.hasFollowUp
                ? 'تم تعديل موعد المتابعة بنجاح'
                : 'تمت جدولة المتابعة بنجاح',
          ),
          backgroundColor: AppTheme.primaryColor,
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } on FirebaseException catch (e) {
      if (!mounted) return;
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        setState(() => _errorMessage = AppConstants.msgLeadReassignedAway);
      } else {
        setState(
          () => _errorMessage = e.message ?? AppConstants.msgGenericError,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = AppConstants.msgGenericError);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep profile stream active when mounted standalone so submit never reads null before emission.
    ref.watch(currentUserProfileProvider);
    final isMobile = context.isMobile;
    final dateLabel = DateFormat('yyyy/MM/dd').format(_selectedDate);
    final timeLabel = _formatTime(_selectedTime);
    final isInPast = _combinedDateTime.isBefore(DateTime.now());

    // [SEC-16]: Guard follow-up type value membership
    final effectiveType =
        AppConstants.allFollowUpTypes.contains(_selectedType)
            ? _selectedType
            : AppConstants.followUpCall;

    final dateButton = InkWell(
      onTap: _isSubmitting ? null : _pickDate,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'تاريخ المتابعة *',
          prefixIcon: Icon(Icons.calendar_today_outlined, size: 20),
        ),
        child: Text(
          dateLabel,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
      ),
    );

    final timeButton = InkWell(
      onTap: _isSubmitting ? null : _pickTime,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'الوقت *',
          prefixIcon: Icon(Icons.access_time, size: 20),
        ),
        child: Text(
          timeLabel,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
      ),
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: isMobile ? 16 : 40,
          vertical: 24,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints:
              ResponsiveUtils.getDialogConstraints(context, maxWidth: 500),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(isMobile ? 18 : 26),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.event_outlined,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.customer.hasFollowUp
                              ? 'تعديل موعد المتابعة'
                              : 'جدولة متابعة جديدة',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontSize: isMobile ? 17 : null,
                                  ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: _isSubmitting
                            ? null
                            : () => Navigator.of(context).pop(false),
                      ),
                    ],
                  ),
                  const Divider(height: 22),

                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: Colors.red.shade700,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: TextStyle(
                                color: Colors.red.shade800,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Follow-up Type
                  DropdownButtonFormField<String>(
                    initialValue: effectiveType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'نوع المتابعة *',
                      prefixIcon: Icon(Icons.category_outlined, size: 20),
                    ),
                    items: AppConstants.allFollowUpTypes.map((type) {
                      final color = AppConstants.followUpTypeColor(type);
                      return DropdownMenuItem<String>(
                        value: type,
                        child: Row(
                          children: [
                            Icon(
                              AppConstants.followUpTypeIcon(type),
                              size: 18,
                              color: color,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                AppConstants.followUpTypeLabel(type),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: _isSubmitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _selectedType = val);
                            }
                          },
                    validator: (val) {
                      if (val == null ||
                          !AppConstants.allFollowUpTypes.contains(val)) {
                        return AppConstants.msgInvalidFollowUpType;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  // Date & Time
                  if (isMobile) ...[
                    dateButton,
                    const SizedBox(height: 14),
                    timeButton,
                  ] else ...[
                    Row(
                      children: [
                        Expanded(child: dateButton),
                        const SizedBox(width: 12),
                        Expanded(child: timeButton),
                      ],
                    ),
                  ],

                  if (isInPast) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.amber.shade800,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'تنبيه: الموعد المختار في الماضي، ستظهر المتابعة كمتأخرة.',
                              style: TextStyle(
                                color: Colors.amber.shade900,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Note
                  TextFormField(
                    controller: _noteController,
                    enabled: !_isSubmitting,
                    maxLines: 3,
                    maxLength: AppConstants.maxShortNoteLength,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(
                        AppConstants.maxShortNoteLength,
                      ),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'ملاحظة المتابعة (اختياري)',
                      hintText: 'مثال: تأكيد موعد المعاينة أو مناقشة خطة السداد',
                      prefixIcon: Icon(Icons.note_alt_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 20),

                  if (isMobile)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isSubmitting
                                ? null
                                : () => Navigator.of(context).pop(false),
                            child: const Text('إلغاء'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _isSubmitting ? null : _submit,
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('حفظ المتابعة'),
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => Navigator.of(context).pop(false),
                          child: const Text('إلغاء'),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: _isSubmitting ? null : _submit,
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('حفظ المتابعة'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
