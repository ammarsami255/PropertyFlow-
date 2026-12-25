import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_utils.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/domain/user_model.dart';
import '../../data/customer_repository.dart';
import '../../domain/customer_model.dart';

/// Admin-only dialog for reassigning a single customer or bulk customers
/// to another active employee (Admin or Sales) within the same company.
class ReassignLeadDialog extends ConsumerStatefulWidget {
  final List<Customer> customers;
  final String? excludeSalesId;

  const ReassignLeadDialog({
    super.key,
    required this.customers,
    this.excludeSalesId,
  });

  @override
  ConsumerState<ReassignLeadDialog> createState() => _ReassignLeadDialogState();
}

class _ReassignLeadDialogState extends ConsumerState<ReassignLeadDialog> {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();

  String? _selectedSalesId;
  bool _isSubmitting = false;
  String? _errorMessage;
  BulkReassignResult? _bulkResult;

  bool get _isSingle => widget.customers.length == 1;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  String _actorNameFor(AppUser user) =>
      user.name.trim().isNotEmpty ? user.name.trim() : user.email.trim();

  String _displayNameForCandidate(AppUser user, AppUser currentUser) {
    final base = user.name.isNotEmpty ? user.name : user.email;
    if (user.uid == currentUser.uid) {
      return '$base (أنا - المسؤول)';
    }
    return base;
  }

  List<AppUser> _buildCandidates({
    required AppUser currentUser,
    required List<AppUser> salesList,
  }) {
    final excluded = <String>{};
    if (widget.excludeSalesId != null && widget.excludeSalesId!.isNotEmpty) {
      excluded.add(widget.excludeSalesId!);
    }
    if (_isSingle && widget.customers.first.salesId.isNotEmpty) {
      excluded.add(widget.customers.first.salesId);
    }

    final seen = <String>{};
    final candidates = <AppUser>[];

    if (currentUser.isActive &&
        currentUser.isAdmin &&
        !excluded.contains(currentUser.uid) &&
        seen.add(currentUser.uid)) {
      candidates.add(currentUser);
    }

    final activeSales = salesList.where((s) => s.isActive).toList()
      ..sort((a, b) {
        final aLabel = a.name.isNotEmpty ? a.name : a.email;
        final bLabel = b.name.isNotEmpty ? b.name : b.email;
        return aLabel.compareTo(bLabel);
      });

    for (final rep in activeSales) {
      if (rep.uid == currentUser.uid) continue;
      if (excluded.contains(rep.uid)) continue;
      if (rep.companyId != currentUser.companyId) continue;
      if (seen.add(rep.uid)) {
        candidates.add(rep);
      }
    }

    return candidates;
  }

  String _mapError(Object error) {
    if (error is FormatException) return error.message;
    if (error is FirebaseException) {
      if (error.code == 'permission-denied' || error.code == 'unauthenticated') {
        return 'ليست لديك صلاحية لنقل العملاء أو تم إيقاف حسابك';
      }
      return error.message ?? AppConstants.msgGenericError;
    }
    return AppConstants.msgGenericError;
  }

  Future<void> _submit(List<AppUser> candidates) async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = ref.read(currentUserProfileProvider).value;
    if (currentUser == null || !currentUser.isActive || !currentUser.isAdmin) {
      setState(() {
        _errorMessage = 'هذا الإجراء متاح للمسؤول النشط فقط';
      });
      return;
    }

    if (widget.customers.isEmpty) {
      setState(() {
        _errorMessage = 'لا يوجد عملاء محددون للنقل';
      });
      return;
    }

    // Re-validate selected target against live active candidates ([SEC-16])
    final target =
        candidates.where((u) => u.uid == _selectedSalesId).firstOrNull;
    if (target == null) {
      setState(() {
        _selectedSalesId = null;
        _errorMessage = AppConstants.msgInvalidTargetSales;
      });
      return;
    }

    final actorId = currentUser.uid;
    final actorName = _actorNameFor(currentUser);
    final targetName = target.name.isNotEmpty ? target.name : target.email;
    final note = _noteController.text.trim();

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(customerRepositoryProvider);

      if (_isSingle) {
        await repo.reassignCustomer(
          customer: widget.customers.first,
          newSalesId: target.uid,
          newSalesName: targetName,
          actorId: actorId,
          actorName: actorName,
          note: note.isEmpty ? null : note,
        );

        if (!mounted) return;
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم نقل العميل إلى "$targetName" بنجاح'),
            backgroundColor: AppTheme.primaryColor,
          ),
        );
      } else {
        final result = await repo.reassignCustomersBulk(
          customers: widget.customers,
          newSalesId: target.uid,
          newSalesName: targetName,
          actorId: actorId,
          actorName: actorName,
          note: note.isEmpty ? null : note,
        );

        if (!mounted) return;
        setState(() {
          _bulkResult = result;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _mapError(e);
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProfileProvider).value;
    final salesAsync = ref.watch(adminSalesListProvider);
    final isMobile = context.isMobile;
    final isAuthorized =
        currentUser != null && currentUser.isActive && currentUser.isAdmin;

    final salesList = salesAsync.value ?? const <AppUser>[];
    final candidates = isAuthorized
        ? _buildCandidates(currentUser: currentUser, salesList: salesList)
        : const <AppUser>[];

    // [SEC-16]: Guard dropdown value membership in live items list
    final effectiveSelectedId =
        candidates.any((u) => u.uid == _selectedSalesId)
            ? _selectedSalesId
            : null;

    final alreadyOwnedCount = (!_isSingle && effectiveSelectedId != null)
        ? widget.customers.where((c) => c.salesId == effectiveSelectedId).length
        : 0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !_isSubmitting && _bulkResult == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !_isSubmitting && _bulkResult != null) {
            Navigator.of(context).pop(_bulkResult!.succeededCount > 0);
          }
        },
        child: Dialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: isMobile ? 16 : 40,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints:
                ResponsiveUtils.getDialogConstraints(context, maxWidth: 520),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(isMobile ? 18 : 26),
              child: _bulkResult != null
                  ? _buildBulkResultView(context, _bulkResult!, isMobile)
                  : _buildFormView(
                      context,
                      currentUser: currentUser,
                      isAuthorized: isAuthorized,
                      salesAsync: salesAsync,
                      candidates: candidates,
                      effectiveSelectedId: effectiveSelectedId,
                      alreadyOwnedCount: alreadyOwnedCount,
                      isMobile: isMobile,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, {required bool isMobile}) {
    return Row(
      children: [
        const Icon(Icons.swap_horiz, color: AppTheme.primaryColor),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _isSingle
                ? 'نقل العميل لمسؤول آخر'
                : 'نقل العملاء (${widget.customers.length})',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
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
              : () => Navigator.of(context).pop(
                    _bulkResult != null
                        ? _bulkResult!.succeededCount > 0
                        : false,
                  ),
        ),
      ],
    );
  }

  Widget _buildFormView(
    BuildContext context, {
    required AppUser? currentUser,
    required bool isAuthorized,
    required AsyncValue<List<AppUser>> salesAsync,
    required List<AppUser> candidates,
    required String? effectiveSelectedId,
    required int alreadyOwnedCount,
    required bool isMobile,
  }) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(context, isMobile: isMobile),
          const Divider(height: 22),

          if (!isAuthorized) ...[
            _buildBanner(
              color: Colors.red,
              icon: Icons.lock_outline,
              text: 'هذا الإجراء متاح للمسؤول النشط فقط.',
            ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('إغلاق'),
              ),
            ),
          ] else if (widget.customers.isEmpty) ...[
            _buildBanner(
              color: Colors.orange,
              icon: Icons.info_outline,
              text: 'لا يوجد عملاء محددون للنقل.',
            ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('إغلاق'),
              ),
            ),
          ] else ...[
            // Target leads summary card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.backgroundColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: _isSingle
                  ? Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor:
                              AppTheme.primaryColor.withValues(alpha: 0.1),
                          child: const Icon(
                            Icons.person_outline,
                            size: 18,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.customers.first.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: AppTheme.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                widget.customers.first.phone,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        const Icon(
                          Icons.groups_outlined,
                          color: AppTheme.primaryColor,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'عدد العملاء المحددين للنقل: ${widget.customers.length}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 14),

            if (_errorMessage != null) ...[
              _buildBanner(
                color: Colors.red,
                icon: Icons.error_outline,
                text: _errorMessage!,
              ),
              const SizedBox(height: 14),
            ],

            if (salesAsync.isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: LinearProgressIndicator(),
              )
            else if (salesAsync.hasError) ...[
              _buildBanner(
                color: Colors.orange,
                icon: Icons.warning_amber_rounded,
                text:
                    'تعذر تحميل قائمة موظفي المبيعات حالياً. يمكنك المحاولة مرة أخرى.',
              ),
              const SizedBox(height: 12),
            ],

            if (candidates.isEmpty && !salesAsync.isLoading) ...[
              _buildBanner(
                color: Colors.orange,
                icon: Icons.person_off_outlined,
                text: 'لا يوجد موظفون نشطون آخرون متاحون للنقل إليهم.',
              ),
              const SizedBox(height: 14),
            ] else ...[
              DropdownButtonFormField<String>(
                key: ValueKey(
                  'reassign_${effectiveSelectedId}_${candidates.map((u) => u.uid).join('|')}',
                ),
                initialValue: effectiveSelectedId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'نقل إلى الموظف *',
                  prefixIcon: Icon(Icons.badge_outlined, size: 20),
                ),
                hint: const Text('اختر مسؤول المبيعات الجديد'),
                items: candidates
                    .map(
                      (u) => DropdownMenuItem<String>(
                        value: u.uid,
                        child: Text(
                          _displayNameForCandidate(u, currentUser!),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _isSubmitting
                    ? null
                    : (val) => setState(() {
                          _selectedSalesId = val;
                          _errorMessage = null;
                        }),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'من فضلك اختر الموظف الجديد';
                  }
                  if (!candidates.any((u) => u.uid == val)) {
                    return AppConstants.msgInvalidTargetSales;
                  }
                  return null;
                },
              ),
              if (alreadyOwnedCount > 0) ...[
                const SizedBox(height: 10),
                _buildBanner(
                  color: Colors.amber.shade800,
                  icon: Icons.info_outline,
                  text:
                      'ملاحظة: سيتم تخطي $alreadyOwnedCount عميل لأنهم مسندون بالفعل لهذا الموظف.',
                ),
              ],
              const SizedBox(height: 14),
              TextFormField(
                controller: _noteController,
                enabled: !_isSubmitting,
                maxLines: 2,
                maxLength: AppConstants.maxShortNoteLength,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(
                    AppConstants.maxShortNoteLength,
                  ),
                ],
                decoration: const InputDecoration(
                  labelText: 'سبب أو ملاحظة النقل (اختياري)',
                  prefixIcon: Icon(Icons.note_alt_outlined, size: 20),
                ),
              ),
            ],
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
                      onPressed: (_isSubmitting ||
                              candidates.isEmpty ||
                              effectiveSelectedId == null)
                          ? null
                          : () => _submit(candidates),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('تأكيد النقل'),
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
                    onPressed: (_isSubmitting ||
                            candidates.isEmpty ||
                            effectiveSelectedId == null)
                        ? null
                        : () => _submit(candidates),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('تأكيد النقل'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildBulkResultView(
    BuildContext context,
    BulkReassignResult result,
    bool isMobile,
  ) {
    final hasAnySuccess = result.succeededCount > 0;
    final headerColor = result.isFullSuccess
        ? AppTheme.primaryColor
        : (hasAnySuccess ? Colors.orange.shade800 : Colors.red.shade700);
    final headerIcon = result.isFullSuccess
        ? Icons.check_circle_outline
        : (hasAnySuccess ? Icons.warning_amber_rounded : Icons.error_outline);
    final headerTitle = result.isFullSuccess
        ? 'اكتمل النقل الجماعي'
        : (hasAnySuccess ? 'اكتمل النقل جزئياً' : 'لم يتم نقل أي عميل');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(context, isMobile: isMobile),
        const Divider(height: 22),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: headerColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: headerColor.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Icon(headerIcon, color: headerColor, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  headerTitle,
                  style: TextStyle(
                    color: headerColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildStatRow(
          label: 'تم نقلهم بنجاح',
          count: result.succeededCount,
          color: Colors.green.shade700,
          icon: Icons.check_circle_outline,
        ),
        const SizedBox(height: 8),
        _buildStatRow(
          label: 'تم تخطيهم (مسندون بالفعل لنفس الموظف)',
          count: result.skippedAlreadyOwnedCount,
          color: Colors.blueGrey.shade700,
          icon: Icons.fast_forward_outlined,
        ),
        const SizedBox(height: 8),
        _buildStatRow(
          label: 'فشل نقلهم',
          count: result.failedCustomerIds.length,
          color: Colors.red.shade700,
          icon: Icons.cancel_outlined,
        ),
        const SizedBox(height: 8),
        _buildStatRow(
          label: 'تخطي سجل الهاتف (رقم غير قياسي)',
          count: result.registrySkippedInvalidPhoneCount,
          color: Colors.orange.shade800,
          icon: Icons.phone_disabled_outlined,
        ),
        if (result.lastError != null) ...[
          const SizedBox(height: 14),
          _buildBanner(
            color: Colors.red,
            icon: Icons.error_outline,
            text: _mapError(result.lastError!),
          ),
        ],
        if (result.notificationFailureCount > 0) ...[
          const SizedBox(height: 14),
          _buildBanner(
            color: Colors.orange.shade800,
            icon: Icons.notifications_off_outlined,
            text: AppConstants.msgReassignNotificationFailed,
          ),
        ],
        const SizedBox(height: 22),
        Align(
          alignment: isMobile ? Alignment.center : Alignment.centerLeft,
          child: SizedBox(
            width: isMobile ? double.infinity : null,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(hasAnySuccess),
              child: const Text('إغلاق'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatRow({
    required String label,
    required int count,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBanner({
    required Color color,
    required IconData icon,
    required String text,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
