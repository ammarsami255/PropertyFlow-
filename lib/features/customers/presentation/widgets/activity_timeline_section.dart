import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../auth/data/auth_repository.dart';
import '../../data/customer_repository.dart';
import '../../domain/customer_activity_model.dart';
import '../../domain/customer_model.dart';

/// Displays a customer's immutable chronological activity timeline and,
/// when [canAddActivity] is true, an inline composer for manual entries.
class ActivityTimelineSection extends ConsumerStatefulWidget {
  final Customer customer;
  final bool canAddActivity;

  const ActivityTimelineSection({
    super.key,
    required this.customer,
    required this.canAddActivity,
  });

  @override
  ConsumerState<ActivityTimelineSection> createState() =>
      _ActivityTimelineSectionState();
}

class _ActivityTimelineSectionState
    extends ConsumerState<ActivityTimelineSection> {
  final _formKey = GlobalKey<FormState>();
  final _summaryController = TextEditingController();

  bool _showComposer = false;
  bool _isSubmitting = false;
  String _selectedType = AppConstants.activityNote;
  String? _composerError;

  @override
  void dispose() {
    _summaryController.dispose();
    super.dispose();
  }

  Future<void> _submitActivity() async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = ref.read(currentUserProfileProvider).value;
    if (currentUser == null || !currentUser.isActive) {
      setState(() => _composerError = AppConstants.msgAccountDisabled);
      return;
    }

    if (!currentUser.isAdmin &&
        widget.customer.salesId != currentUser.uid) {
      setState(() => _composerError = AppConstants.msgLeadReassignedAway);
      return;
    }

    final actorName = currentUser.name.trim().isNotEmpty
        ? currentUser.name.trim()
        : currentUser.email.trim();

    setState(() {
      _isSubmitting = true;
      _composerError = null;
    });

    try {
      await ref.read(customerRepositoryProvider).addManualActivity(
            customer: widget.customer,
            type: _selectedType,
            summary: _summaryController.text,
            actorId: currentUser.uid,
            actorName: actorName,
          );

      if (!mounted) return;
      _summaryController.clear();
      setState(() {
        _showComposer = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت إضافة النشاط للسجل بنجاح'),
          backgroundColor: AppTheme.primaryColor,
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() => _composerError = e.message);
    } on FirebaseException catch (e) {
      if (!mounted) return;
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        setState(() => _composerError = AppConstants.msgLeadReassignedAway);
      } else {
        setState(
          () => _composerError = e.message ?? AppConstants.msgGenericError,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _composerError = AppConstants.msgGenericError);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep profile stream active when mounted standalone so submit never reads null before emission.
    ref.watch(currentUserProfileProvider);
    final activitiesAsync =
        ref.watch(customerActivitiesProvider(widget.customer.id));
    final dateFormatter = DateFormat('yyyy/MM/dd - hh:mm a');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header row
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.history,
                  size: 20,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 8),
                Text(
                  'سجل الأنشطة',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                if (activitiesAsync.hasValue) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${activitiesAsync.value!.length}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (widget.canAddActivity)
              TextButton.icon(
                onPressed: _isSubmitting
                    ? null
                    : () => setState(() {
                          _showComposer = !_showComposer;
                          _composerError = null;
                        }),
                icon: Icon(
                  _showComposer ? Icons.close : Icons.add_comment_outlined,
                  size: 18,
                ),
                label: Text(_showComposer ? 'إغلاق' : 'إضافة نشاط'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.primaryColor,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                ),
              ),
          ],
        ),

        // Inline manual activity composer
        if (widget.canAddActivity && _showComposer) ...[
          const SizedBox(height: 10),
          _buildComposer(context),
        ],
        const SizedBox(height: 12),

        // Timeline content
        activitiesAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                SizedBox(height: 8),
                Text(
                  'جاري تحميل سجل الأنشطة...',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          error: (error, _) {
            final isPermissionDenied = error is FirebaseException &&
                (error.code == 'permission-denied' ||
                    error.code == 'unauthenticated');
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Column(
                children: [
                  Icon(
                    isPermissionDenied
                        ? Icons.lock_outline
                        : Icons.error_outline,
                    color: Colors.red.shade700,
                    size: 24,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isPermissionDenied
                        ? AppConstants.msgLeadReassignedAway
                        : AppConstants.msgGenericError,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.red.shade800,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!isPermissionDenied) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => ref.invalidate(
                        customerActivitiesProvider(widget.customer.id),
                      ),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ],
              ),
            );
          },
          data: (activities) {
            if (activities.isEmpty) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 22,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.backgroundColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.history_toggle_off,
                      size: 28,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'لا توجد أنشطة مسجلة لهذا العميل بعد',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              );
            }

            return Column(
              children: [
                for (var i = 0; i < activities.length; i++)
                  _buildTimelineItem(
                    context,
                    activity: activities[i],
                    dateFormatter: dateFormatter,
                    isLast: i == activities.length - 1,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildComposer(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.3)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'نوع النشاط',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: AppConstants.manualActivityTypes.map((type) {
                final isSelected = _selectedType == type;
                final color = AppConstants.activityTypeColor(type);
                return ChoiceChip(
                  selected: isSelected,
                  showCheckmark: false,
                  avatar: Icon(
                    AppConstants.activityTypeIcon(type),
                    size: 16,
                    color: isSelected ? Colors.white : color,
                  ),
                  label: Text(
                    AppConstants.activityTypeLabel(type),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? Colors.white : AppTheme.textPrimary,
                    ),
                  ),
                  selectedColor: color,
                  backgroundColor: Colors.white,
                  side: BorderSide(
                    color: isSelected ? color : AppTheme.borderColor,
                  ),
                  onSelected: _isSubmitting
                      ? null
                      : (_) => setState(() => _selectedType = type),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _summaryController,
              enabled: !_isSubmitting,
              maxLines: 2,
              maxLength: AppConstants.maxActivitySummaryLength,
              inputFormatters: [
                LengthLimitingTextInputFormatter(
                  AppConstants.maxActivitySummaryLength,
                ),
              ],
              decoration: const InputDecoration(
                labelText: 'تفاصيل النشاط *',
                hintText: 'اكتب ملخص المكالمة أو الاجتماع أو الملاحظة...',
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return AppConstants.msgInvalidActivitySummary;
                }
                if (val.trim().length > AppConstants.maxActivitySummaryLength) {
                  return AppConstants.msgTextTooLong;
                }
                return null;
              },
            ),
            if (_composerError != null) ...[
              const SizedBox(height: 8),
              Text(
                _composerError!,
                style: TextStyle(
                  color: Colors.red.shade700,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => setState(() {
                            _showComposer = false;
                            _composerError = null;
                          }),
                  child: const Text('إلغاء'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _submitActivity,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send, size: 16),
                  label: const Text('حفظ النشاط'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineItem(
    BuildContext context, {
    required CustomerActivity activity,
    required DateFormat dateFormatter,
    required bool isLast,
  }) {
    final color = AppConstants.activityTypeColor(activity.type);
    final icon = AppConstants.activityTypeIcon(activity.type);
    final typeLabel = AppConstants.activityTypeLabel(activity.type);
    final hasChangePill =
        (activity.oldValue != null && activity.oldValue!.isNotEmpty) ||
            (activity.newValue != null && activity.newValue!.isNotEmpty);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Icon column + vertical connector line
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Icon(icon, size: 15, color: color),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: AppTheme.borderColor,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Activity card
          Expanded(
            child: Container(
              margin: EdgeInsets.only(bottom: isLast ? 0 : 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          typeLabel,
                          style: TextStyle(
                            color: color,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        dateFormatter.format(activity.createdAt.toLocal()),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    activity.summary,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textPrimary,
                      height: 1.45,
                    ),
                  ),
                  if (hasChangePill) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.backgroundColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.borderColor),
                      ),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (activity.oldValue != null &&
                              activity.oldValue!.isNotEmpty)
                            Text(
                              activity.oldValue!,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.textSecondary,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          if (activity.oldValue != null &&
                              activity.oldValue!.isNotEmpty &&
                              activity.newValue != null &&
                              activity.newValue!.isNotEmpty)
                            const Icon(
                              Icons.arrow_back,
                              size: 13,
                              color: AppTheme.textSecondary,
                            ),
                          if (activity.newValue != null &&
                              activity.newValue!.isNotEmpty)
                            Text(
                              activity.newValue!,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: color,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.person_outline,
                        size: 13,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          activity.actorName.isNotEmpty
                              ? activity.actorName
                              : AppConstants.msgUnknownEmployee,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
