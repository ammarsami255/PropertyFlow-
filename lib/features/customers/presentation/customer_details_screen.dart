import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../data/customer_repository.dart';
import '../domain/customer_model.dart';
import 'widgets/activity_timeline_section.dart';
import 'widgets/customer_contact_actions.dart';
import 'widgets/follow_up_dialog.dart';
import 'widgets/reassign_lead_dialog.dart';

class CustomerDetailsScreen extends ConsumerStatefulWidget {
  final Customer customer;

  const CustomerDetailsScreen({
    super.key,
    required this.customer,
  });

  @override
  ConsumerState<CustomerDetailsScreen> createState() =>
      _CustomerDetailsScreenState();
}

class _CustomerDetailsScreenState extends ConsumerState<CustomerDetailsScreen> {
  final _formKey = GlobalKey<FormState>();

  late String _status;
  String? _leadSource;
  String? _lostReason;

  late final TextEditingController _priceController;
  late final TextEditingController _notesController;
  late final TextEditingController _leadSourceNoteController;
  late final TextEditingController _lostReasonNoteController;

  bool _isEditing = false;
  bool _isSaving = false;
  bool _isProcessingFollowUp = false;
  Customer? _editBaseline;

  String? _resolvedForSalesId;
  String? _salesName;

  @override
  void initState() {
    super.initState();
    _status = AppConstants.allStatuses.contains(widget.customer.status)
        ? widget.customer.status
        : AppConstants.statusFresh;
    _leadSource = widget.customer.leadSource;
    _lostReason = widget.customer.lostReason;

    _priceController = TextEditingController();
    _notesController = TextEditingController();
    _leadSourceNoteController = TextEditingController();
    _lostReasonNoteController = TextEditingController();
  }

  @override
  void dispose() {
    _priceController.dispose();
    _notesController.dispose();
    _leadSourceNoteController.dispose();
    _lostReasonNoteController.dispose();
    super.dispose();
  }

  void _syncEditStateFromCustomer(Customer customer) {
    _status = AppConstants.allStatuses.contains(customer.status)
        ? customer.status
        : AppConstants.statusFresh;
    _leadSource = (customer.leadSource != null &&
            AppConstants.allLeadSources.contains(customer.leadSource))
        ? customer.leadSource
        : null;
    _lostReason = (customer.lostReason != null &&
            AppConstants.allLostReasons.contains(customer.lostReason))
        ? customer.lostReason
        : null;
    _priceController.text = _formatPriceForInput(customer.price);
    _notesController.text = customer.notes ?? '';
    _leadSourceNoteController.text = customer.leadSourceNote ?? '';
    _lostReasonNoteController.text = customer.lostReasonNote ?? '';
  }

  String _formatPriceForInput(double price) {
    if (price == price.roundToDouble()) {
      return price.toInt().toString();
    }
    return price.toString();
  }

  double? _parseValidPrice(String raw) {
    final cleaned = raw.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null ||
        !parsed.isFinite ||
        parsed < 0 ||
        parsed > AppConstants.maxCustomerPrice) {
      return null;
    }
    return parsed;
  }

  void _ensureSalesNameLoaded(String salesId) {
    if (_resolvedForSalesId == salesId) return;
    _resolvedForSalesId = salesId;
    _salesName = null;

    if (salesId.trim().isEmpty) {
      _salesName = AppConstants.msgUnknownEmployee;
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _resolvedForSalesId != salesId) return;
      final repo = ref.read(customerRepositoryProvider);
      final name = await repo.resolveSalesName(salesId);
      if (!mounted || _resolvedForSalesId != salesId) return;
      // [SEC-16]: Never fall back to raw UID
      setState(() {
        _salesName = (name != null && name.trim().isNotEmpty)
            ? name.trim()
            : AppConstants.msgUnknownEmployee;
      });
    });
  }

  void _showSnackBar(String message, {Color backgroundColor = AppTheme.primaryColor}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
      ),
    );
  }

  Future<void> _saveChanges(Customer liveCustomer) async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = ref.read(currentUserProfileProvider).value;
    if (currentUser == null || !currentUser.isActive) {
      _showSnackBar(
        AppConstants.msgAccountDisabled,
        backgroundColor: Colors.red,
      );
      return;
    }

    final canEdit = currentUser.isAdmin ||
        (currentUser.isSales && liveCustomer.salesId == currentUser.uid);
    if (!canEdit) {
      setState(() {
        _isEditing = false;
        _editBaseline = null;
      });
      _showSnackBar(
        AppConstants.msgLeadReassignedAway,
        backgroundColor: Colors.red,
      );
      return;
    }

    // [SEC-07] & [SEC-12]: Strict price validation; never silently keep old price
    final parsedPrice = _parseValidPrice(_priceController.text);
    if (parsedPrice == null) {
      _showSnackBar(
        AppConstants.msgInvalidPrice,
        backgroundColor: Colors.red,
      );
      return;
    }

    final isLost = _status == AppConstants.statusLost;
    if (isLost &&
        (_lostReason == null ||
            !AppConstants.allLostReasons.contains(_lostReason))) {
      _showSnackBar(
        AppConstants.msgLostReasonRequired,
        backgroundColor: Colors.red,
      );
      return;
    }

    final trimmedNotes = _notesController.text.trim();
    final effectiveLeadSource = (_leadSource != null &&
            AppConstants.allLeadSources.contains(_leadSource))
        ? _leadSource
        : null;
    final trimmedLeadSourceNote = _leadSourceNoteController.text.trim();
    final trimmedLostReasonNote = _lostReasonNoteController.text.trim();

    final baseline = _editBaseline ?? liveCustomer;
    final updated = baseline.copyWith(
      status: _status,
      price: parsedPrice,
      notes: trimmedNotes.isEmpty ? null : trimmedNotes,
      clearNotes: trimmedNotes.isEmpty,
      leadSource: effectiveLeadSource,
      leadSourceNote:
          effectiveLeadSource != null ? trimmedLeadSourceNote : null,
      clearLeadSource: effectiveLeadSource == null,
      lostReason: isLost ? _lostReason : null,
      lostReasonNote: isLost ? trimmedLostReasonNote : null,
      clearLostReason: !isLost,
    );

    final actorName = currentUser.name.trim().isNotEmpty
        ? currentUser.name.trim()
        : currentUser.email.trim();

    setState(() => _isSaving = true);
    try {
      await ref.read(customerRepositoryProvider).updateCustomerFields(
            original: baseline,
            updated: updated,
            actorId: currentUser.uid,
            actorName: actorName,
          );

      if (!mounted) return;
      setState(() {
        _isEditing = false;
        _editBaseline = null;
      });
      _showSnackBar('تم تحديث بيانات العميل بنجاح');
    } on FormatException catch (e) {
      _showSnackBar(e.message, backgroundColor: Colors.red);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        if (mounted) {
          setState(() {
            _isEditing = false;
            _editBaseline = null;
          });
        }
        _showSnackBar(
          AppConstants.msgLeadReassignedAway,
          backgroundColor: Colors.red,
        );
      } else {
        _showSnackBar(
          e.message ?? AppConstants.msgGenericError,
          backgroundColor: Colors.red,
        );
      }
    } catch (_) {
      _showSnackBar(AppConstants.msgGenericError, backgroundColor: Colors.red);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openFollowUpDialog(Customer liveCustomer) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => FollowUpDialog(customer: liveCustomer),
    );
  }

  Future<void> _openReassignDialog(Customer liveCustomer) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => ReassignLeadDialog(
        customers: [liveCustomer],
        excludeSalesId: liveCustomer.salesId,
      ),
    );
  }

  Future<void> _handleCompleteFollowUp(Customer liveCustomer) async {
    final currentUser = ref.read(currentUserProfileProvider).value;
    if (currentUser == null || !currentUser.isActive) {
      _showSnackBar(
        AppConstants.msgAccountDisabled,
        backgroundColor: Colors.red,
      );
      return;
    }

    final canEdit = currentUser.isAdmin ||
        (currentUser.isSales && liveCustomer.salesId == currentUser.uid);
    if (!canEdit) {
      _showSnackBar(
        AppConstants.msgLeadReassignedAway,
        backgroundColor: Colors.red,
      );
      return;
    }

    final result = await showDialog<_CompleteFollowUpResult>(
      context: context,
      builder: (_) => const _CompleteFollowUpDialog(),
    );
    if (result == null || !mounted) return;

    final actorName = currentUser.name.trim().isNotEmpty
        ? currentUser.name.trim()
        : currentUser.email.trim();

    setState(() => _isProcessingFollowUp = true);
    try {
      await ref.read(customerRepositoryProvider).completeFollowUp(
            customer: liveCustomer,
            completionNote: result.note,
            actorId: currentUser.uid,
            actorName: actorName,
          );
      _showSnackBar('تم إتمام المتابعة بنجاح');
    } on FormatException catch (e) {
      _showSnackBar(e.message, backgroundColor: Colors.red);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        _showSnackBar(
          AppConstants.msgLeadReassignedAway,
          backgroundColor: Colors.red,
        );
      } else {
        _showSnackBar(
          e.message ?? AppConstants.msgGenericError,
          backgroundColor: Colors.red,
        );
      }
    } catch (_) {
      _showSnackBar(AppConstants.msgGenericError, backgroundColor: Colors.red);
    } finally {
      if (mounted) setState(() => _isProcessingFollowUp = false);
    }
  }

  Future<void> _handleClearFollowUp(Customer liveCustomer) async {
    final currentUser = ref.read(currentUserProfileProvider).value;
    if (currentUser == null || !currentUser.isActive) {
      _showSnackBar(
        AppConstants.msgAccountDisabled,
        backgroundColor: Colors.red,
      );
      return;
    }

    final canEdit = currentUser.isAdmin ||
        (currentUser.isSales && liveCustomer.salesId == currentUser.uid);
    if (!canEdit) {
      _showSnackBar(
        AppConstants.msgLeadReassignedAway,
        backgroundColor: Colors.red,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          title: const Text(
            'إلغاء المتابعة',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const Text(
            'هل أنت متأكد من إلغاء المتابعة المجدولة لهذا العميل؟',
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('تراجع'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade600,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('إلغاء المتابعة'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    final actorName = currentUser.name.trim().isNotEmpty
        ? currentUser.name.trim()
        : currentUser.email.trim();

    setState(() => _isProcessingFollowUp = true);
    try {
      await ref.read(customerRepositoryProvider).clearFollowUp(
            customer: liveCustomer,
            actorId: currentUser.uid,
            actorName: actorName,
          );
      _showSnackBar('تم إلغاء المتابعة المجدولة');
    } on FormatException catch (e) {
      _showSnackBar(e.message, backgroundColor: Colors.red);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        _showSnackBar(
          AppConstants.msgLeadReassignedAway,
          backgroundColor: Colors.red,
        );
      } else {
        _showSnackBar(
          e.message ?? AppConstants.msgGenericError,
          backgroundColor: Colors.red,
        );
      }
    } catch (_) {
      _showSnackBar(AppConstants.msgGenericError, backgroundColor: Colors.red);
    } finally {
      if (mounted) setState(() => _isProcessingFollowUp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProfileProvider).value;

    // [SEC-09] & [SEC-17]: Gate access immediately if user profile is disabled
    if (currentUser == null || !currentUser.isActive) {
      return _buildAccessDeniedScaffold(
        message: 'تم نقل العميل أو لم تعد تملك صلاحية الوصول إليه',
        icon: Icons.lock_outline,
      );
    }

    // [SEC-09] & [SEC-17]: Watch live customer document instead of stale widget.customer
    final customerAsync = ref.watch(customerByIdProvider(widget.customer.id));

    return customerAsync.when(
      loading: () => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('تفاصيل العميل')),
          body: const Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, _) {
        final isPermissionDenied = error is FirebaseException &&
            (error.code == 'permission-denied' ||
                error.code == 'unauthenticated');
        if (isPermissionDenied) {
          return _buildAccessDeniedScaffold(
            message: 'تم نقل العميل أو لم تعد تملك صلاحية الوصول إليه',
            icon: Icons.lock_outline,
          );
        }
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: const Text('تفاصيل العميل')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.red.shade400,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      AppConstants.msgGenericError,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_forward, size: 18),
                          label: const Text('رجوع'),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => ref.invalidate(
                            customerByIdProvider(widget.customer.id),
                          ),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      data: (liveCustomer) {
        if (liveCustomer == null) {
          return _buildAccessDeniedScaffold(
            message: 'تم نقل العميل أو لم تعد تملك صلاحية الوصول إليه',
            icon: Icons.person_off_outlined,
          );
        }

        // Re-resolve sales name reactively if owner changes
        _ensureSalesNameLoaded(liveCustomer.salesId);

        final canEdit = currentUser.isActive &&
            (currentUser.isAdmin ||
                (currentUser.isSales && liveCustomer.salesId == currentUser.uid));
        final canReassign = currentUser.isActive && currentUser.isAdmin;
        final isEditingActive = _isEditing && canEdit;

        final displayStatus = isEditingActive ? _status : liveCustomer.status;
        final effectiveEditStatus =
            AppConstants.allStatuses.contains(_status)
                ? _status
                : (AppConstants.allStatuses.contains(liveCustomer.status)
                    ? liveCustomer.status
                    : AppConstants.statusFresh);
        final effectiveEditLeadSource = (_leadSource != null &&
                AppConstants.allLeadSources.contains(_leadSource))
            ? _leadSource
            : null;
        final effectiveEditLostReason = (_lostReason != null &&
                AppConstants.allLostReasons.contains(_lostReason))
            ? _lostReason
            : null;

        final dateFormatter = DateFormat('yyyy/MM/dd - hh:mm a');
        final isMobile = context.isMobile;

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                liveCustomer.name,
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                if (canReassign && !isEditingActive)
                  IconButton(
                    icon: const Icon(Icons.swap_horiz),
                    tooltip: 'نقل العميل',
                    onPressed: () => _openReassignDialog(liveCustomer),
                  ),
                if (canEdit && !isEditingActive)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'تعديل',
                    onPressed: () => setState(() {
                      _editBaseline = liveCustomer;
                      _syncEditStateFromCustomer(liveCustomer);
                      _isEditing = true;
                    }),
                  ),
              ],
            ),
            body: SingleChildScrollView(
              padding: context.screenPadding,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Main customer info & edit card
                      Card(
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: AppTheme.borderColor),
                        ),
                        child: Padding(
                          padding: isMobile
                              ? const EdgeInsets.all(18)
                              : const EdgeInsets.all(28),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Header: Name & Status Badge
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      radius: 26,
                                      backgroundColor: AppTheme.primaryColor
                                          .withValues(alpha: 0.1),
                                      child: const Icon(
                                        Icons.person,
                                        size: 28,
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            alignment:
                                                WrapAlignment.spaceBetween,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            spacing: 8,
                                            runSpacing: 6,
                                            children: [
                                              Text(
                                                liveCustomer.name,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleLarge
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppConstants
                                                          .statusColor(
                                                    displayStatus,
                                                  ).withValues(alpha: 0.15),
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                  border: Border.all(
                                                    color: AppConstants
                                                            .statusColor(
                                                      displayStatus,
                                                    ).withValues(alpha: 0.5),
                                                  ),
                                                ),
                                                child: Text(
                                                  AppConstants.statusLabel(
                                                    displayStatus,
                                                  ),
                                                  style: TextStyle(
                                                    color: AppConstants
                                                        .statusColor(
                                                      displayStatus,
                                                    ),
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
                                              Icon(
                                                Icons.phone,
                                                size: 16,
                                                color: Colors.grey.shade600,
                                              ),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: Text(
                                                  liveCustomer.phone,
                                                  textDirection:
                                                      TextDirection.ltr,
                                                  style: TextStyle(
                                                    color: Colors.grey.shade800,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: 0.5,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          CustomerContactActions(
                                            customer: liveCustomer,
                                            compact: false,
                                            canLogActivity: canEdit,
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
                                      value:
                                          liveCustomer.email?.isNotEmpty == true
                                              ? liveCustomer.email!
                                              : 'غير متوفر',
                                    ),
                                    _buildSalesOwnerItem(
                                      context,
                                      liveCustomer: liveCustomer,
                                      canReassign: canReassign,
                                    ),
                                    _buildDetailItem(
                                      context,
                                      icon: Icons.apartment_outlined,
                                      label: 'المشروع',
                                      value: liveCustomer.projectName ??
                                          'غير محدد',
                                    ),
                                    _buildDetailItem(
                                      context,
                                      icon: Icons.meeting_room_outlined,
                                      label: 'الوحدة',
                                      value:
                                          liveCustomer.unitName ?? 'غير محدد',
                                    ),
                                    _buildDetailItem(
                                      context,
                                      icon: Icons.calendar_today_outlined,
                                      label: 'تاريخ الإضافة',
                                      value: dateFormatter.format(
                                        liveCustomer.createdAt.toLocal(),
                                      ),
                                    ),
                                    _buildLeadSourceSummaryItem(
                                      context,
                                      liveCustomer,
                                    ),
                                  ],
                                ),

                                // Lost Reason Display (View Mode)
                                if (!isEditingActive &&
                                    (liveCustomer.status ==
                                            AppConstants.statusLost ||
                                        liveCustomer.lostReason != null)) ...[
                                  const SizedBox(height: 20),
                                  _buildLostReasonBanner(liveCustomer),
                                ],

                                const Divider(height: 32),

                                // Price Section
                                Text(
                                  'السعر المعروض للعميل',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
                                if (isEditingActive)
                                  TextFormField(
                                    controller: _priceController,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'السعر *',
                                      suffixText: AppConstants.currency,
                                    ),
                                    validator: (val) {
                                      if (val == null || val.trim().isEmpty) {
                                        return AppConstants.msgRequiredField;
                                      }
                                      if (_parseValidPrice(val) == null) {
                                        return AppConstants.msgInvalidPrice;
                                      }
                                      return null;
                                    },
                                  )
                                else
                                  Text(
                                    '${NumberFormat('#,###.##').format(liveCustomer.price)} ${AppConstants.currency}',
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                const SizedBox(height: 22),

                                // Status, Lost Reason, and Lead Source (Edit Mode)
                                if (isEditingActive) ...[
                                  DropdownButtonFormField<String>(
                                    key: ValueKey(
                                      'edit_status_$effectiveEditStatus',
                                    ),
                                    initialValue: effectiveEditStatus,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'الحالة *',
                                      prefixIcon: Icon(
                                        Icons.flag_outlined,
                                        size: 20,
                                      ),
                                    ),
                                    items: AppConstants.allStatuses
                                        .map(
                                          (st) => DropdownMenuItem(
                                            value: st,
                                            child: Text(
                                              AppConstants.statusLabel(st),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (st) {
                                      if (st != null) {
                                        setState(() {
                                          _status = st;
                                          if (st != AppConstants.statusLost) {
                                            _lostReason = null;
                                            _lostReasonNoteController.clear();
                                          }
                                        });
                                      }
                                    },
                                  ),
                                  if (effectiveEditStatus ==
                                      AppConstants.statusLost) ...[
                                    const SizedBox(height: 16),
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade50
                                            .withValues(alpha: 0.65),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.red.shade200,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          DropdownButtonFormField<String?>(
                                            key: ValueKey(
                                              'edit_lost_$effectiveEditLostReason',
                                            ),
                                            initialValue:
                                                effectiveEditLostReason,
                                            isExpanded: true,
                                            decoration: const InputDecoration(
                                              labelText: 'سبب الخسارة *',
                                              prefixIcon: Icon(
                                                Icons.heart_broken_outlined,
                                                size: 20,
                                              ),
                                            ),
                                            hint: const Text(
                                              'اختر سبب الخسارة',
                                            ),
                                            items: AppConstants.allLostReasons
                                                .map(
                                                  (reason) =>
                                                      DropdownMenuItem<String?>(
                                                    value: reason,
                                                    child: Row(
                                                      children: [
                                                        Icon(
                                                          AppConstants
                                                              .lostReasonIcon(
                                                            reason,
                                                          ),
                                                          size: 17,
                                                          color: AppConstants
                                                              .lostReasonColor(
                                                            reason,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Flexible(
                                                          child: Text(
                                                            AppConstants
                                                                .lostReasonLabel(
                                                              reason,
                                                            ),
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                )
                                                .toList(),
                                            onChanged: (val) => setState(
                                              () => _lostReason = val,
                                            ),
                                            validator: (val) {
                                              if (_status ==
                                                      AppConstants.statusLost &&
                                                  (val == null ||
                                                      !AppConstants
                                                          .allLostReasons
                                                          .contains(val))) {
                                                return AppConstants
                                                    .msgLostReasonRequired;
                                              }
                                              return null;
                                            },
                                          ),
                                          const SizedBox(height: 12),
                                          TextFormField(
                                            controller:
                                                _lostReasonNoteController,
                                            maxLines: 2,
                                            maxLength:
                                                AppConstants.maxShortNoteLength,
                                            inputFormatters: [
                                              LengthLimitingTextInputFormatter(
                                                AppConstants.maxShortNoteLength,
                                              ),
                                            ],
                                            decoration: const InputDecoration(
                                              labelText:
                                                  'تفاصيل إضافية لسبب الخسارة (اختياري)',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 18),
                                  DropdownButtonFormField<String?>(
                                    key: ValueKey(
                                      'edit_source_$effectiveEditLeadSource',
                                    ),
                                    initialValue: effectiveEditLeadSource,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'مصدر العميل (اختياري)',
                                      prefixIcon: Icon(
                                        Icons.campaign_outlined,
                                        size: 20,
                                      ),
                                    ),
                                    items: [
                                      const DropdownMenuItem<String?>(
                                        value: null,
                                        child: Text(
                                          'غير محدد',
                                          style: TextStyle(color: Colors.grey),
                                        ),
                                      ),
                                      ...AppConstants.allLeadSources.map(
                                        (src) => DropdownMenuItem<String?>(
                                          value: src,
                                          child: Row(
                                            children: [
                                              Icon(
                                                AppConstants.leadSourceIcon(
                                                  src,
                                                ),
                                                size: 17,
                                                color: AppConstants
                                                    .leadSourceColor(src),
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  AppConstants.leadSourceLabel(
                                                    src,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                    onChanged: (val) {
                                      setState(() {
                                        _leadSource = val;
                                        if (val == null) {
                                          _leadSourceNoteController.clear();
                                        }
                                      });
                                    },
                                  ),
                                  if (effectiveEditLeadSource != null) ...[
                                    const SizedBox(height: 12),
                                    TextFormField(
                                      controller: _leadSourceNoteController,
                                      maxLength:
                                          AppConstants.maxShortNoteLength,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                          AppConstants.maxShortNoteLength,
                                        ),
                                      ],
                                      decoration: const InputDecoration(
                                        labelText:
                                            'تفاصيل مصدر العميل (اختياري)',
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 22),
                                ],

                                // Notes Section
                                Text(
                                  'الملاحظات',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
                                if (isEditingActive)
                                  TextFormField(
                                    controller: _notesController,
                                    maxLines: 4,
                                    maxLength:
                                        AppConstants.maxCustomerNotesLength,
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                        AppConstants.maxCustomerNotesLength,
                                      ),
                                    ],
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
                                      border: Border.all(
                                        color: AppTheme.borderColor,
                                      ),
                                    ),
                                    child: Text(
                                      liveCustomer.notes?.isNotEmpty == true
                                          ? liveCustomer.notes!
                                          : 'لا توجد ملاحظات مسجلة.',
                                      style: TextStyle(
                                        color: Colors.grey.shade700,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),

                                if (isEditingActive) ...[
                                  const SizedBox(height: 28),
                                  if (isMobile)
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: _isSaving
                                                ? null
                                                : () => setState(() {
                                                      _isEditing = false;
                                                      _editBaseline = null;
                                                    }),
                                            child: const Text('إلغاء'),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: ElevatedButton(
                                            onPressed: _isSaving
                                                ? null
                                                : () =>
                                                    _saveChanges(liveCustomer),
                                            child: _isSaving
                                                ? const SizedBox(
                                                    width: 20,
                                                    height: 20,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: Colors.white,
                                                    ),
                                                  )
                                                : const Text('حفظ التعديلات'),
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        OutlinedButton(
                                          onPressed: _isSaving
                                              ? null
                                              : () => setState(() {
                                                    _isEditing = false;
                                                    _editBaseline = null;
                                                  }),
                                          child: const Text('إلغاء'),
                                        ),
                                        const SizedBox(width: 12),
                                        ElevatedButton(
                                          onPressed: _isSaving
                                              ? null
                                              : () =>
                                                  _saveChanges(liveCustomer),
                                          child: _isSaving
                                              ? const SizedBox(
                                                  width: 20,
                                                  height: 20,
                                                  child:
                                                      CircularProgressIndicator(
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

                      const SizedBox(height: 16),

                      // Follow-up Card
                      _buildFollowUpCard(
                        context,
                        liveCustomer: liveCustomer,
                        canEdit: canEdit,
                        dateFormatter: dateFormatter,
                        isMobile: isMobile,
                      ),

                      const SizedBox(height: 16),

                      // Activity Timeline Card
                      Card(
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: AppTheme.borderColor),
                        ),
                        child: Padding(
                          padding: isMobile
                              ? const EdgeInsets.all(16)
                              : const EdgeInsets.all(24),
                          child: ActivityTimelineSection(
                            customer: liveCustomer,
                            canAddActivity: canEdit,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAccessDeniedScaffold({
    required String message,
    required IconData icon,
  }) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('تفاصيل العميل')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: Colors.red.shade50,
                    child: Icon(icon, size: 32, color: Colors.red.shade600),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: const Text('العودة'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSalesOwnerItem(
    BuildContext context, {
    required Customer liveCustomer,
    required bool canReassign,
  }) {
    final ownerText = _salesName ?? 'جاري التحميل...';
    return SizedBox(
      width: context.isMobile ? double.infinity : 300,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.badge_outlined,
            size: 20,
            color: AppTheme.primaryColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مسؤول المبيعات',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      ownerText,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (canReassign)
                      InkWell(
                        onTap: () => _openReassignDialog(liveCustomer),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                AppTheme.primaryColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color:
                                  AppTheme.primaryColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.swap_horiz,
                                size: 13,
                                color: AppTheme.primaryColor,
                              ),
                              SizedBox(width: 3),
                              Text(
                                'نقل',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeadSourceSummaryItem(
    BuildContext context,
    Customer liveCustomer,
  ) {
    final source = liveCustomer.leadSource;
    final hasSource =
        source != null && AppConstants.allLeadSources.contains(source);
    final note = liveCustomer.leadSourceNote;

    return SizedBox(
      width: context.isMobile ? double.infinity : 300,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            hasSource
                ? AppConstants.leadSourceIcon(source)
                : Icons.campaign_outlined,
            size: 20,
            color: hasSource
                ? AppConstants.leadSourceColor(source)
                : AppTheme.primaryColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مصدر العميل',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 2),
                Text(
                  hasSource ? AppConstants.leadSourceLabel(source) : 'غير محدد',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                if (note != null && note.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    note,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLostReasonBanner(Customer liveCustomer) {
    final reason = liveCustomer.lostReason;
    final hasValidReason =
        reason != null && AppConstants.allLostReasons.contains(reason);
    final color = hasValidReason
        ? AppConstants.lostReasonColor(reason)
        : Colors.red.shade700;
    final icon = hasValidReason
        ? AppConstants.lostReasonIcon(reason)
        : Icons.heart_broken_outlined;
    final label = hasValidReason
        ? AppConstants.lostReasonLabel(reason)
        : 'غير محدد';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'سبب الخسارة',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.red.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.red.shade900,
                  ),
                ),
                if (liveCustomer.lostReasonNote?.isNotEmpty == true) ...[
                  const SizedBox(height: 4),
                  Text(
                    liveCustomer.lostReasonNote!,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.red.shade800,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFollowUpCard(
    BuildContext context, {
    required Customer liveCustomer,
    required bool canEdit,
    required DateFormat dateFormatter,
    required bool isMobile,
  }) {
    final hasFollowUp = liveCustomer.hasFollowUp;
    final now = DateTime.now();

    final String badgeText;
    final Color badgeColor;
    if (!hasFollowUp) {
      badgeText = 'لا توجد متابعة مجدولة';
      badgeColor = Colors.blueGrey;
    } else if (liveCustomer.isFollowUpOverdueAt(now)) {
      badgeText = 'متأخرة';
      badgeColor = Colors.red.shade700;
    } else if (liveCustomer.isFollowUpDueTodayAt(now)) {
      badgeText = 'اليوم';
      badgeColor = Colors.orange.shade800;
    } else {
      badgeText = 'قادمة';
      badgeColor = Colors.blue.shade700;
    }

    final followUpType = liveCustomer.followUpType;
    final hasValidType = followUpType != null &&
        AppConstants.allFollowUpTypes.contains(followUpType);

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.borderColor),
      ),
      child: Padding(
        padding: isMobile ? const EdgeInsets.all(16) : const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                      Icons.event_note_outlined,
                      size: 20,
                      color: AppTheme.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'المتابعة القادمة',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (hasFollowUp) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 14,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              hasValidType
                                  ? AppConstants.followUpTypeIcon(followUpType)
                                  : Icons.event_outlined,
                              size: 18,
                              color: hasValidType
                                  ? AppConstants.followUpTypeColor(followUpType)
                                  : badgeColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              hasValidType
                                  ? AppConstants.followUpTypeLabel(followUpType)
                                  : 'متابعة',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.schedule,
                              size: 16,
                              color: AppTheme.textSecondary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              dateFormatter.format(
                                liveCustomer.nextFollowUpAt!.toLocal(),
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: badgeColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (liveCustomer.followUpNote?.isNotEmpty == true) ...[
                      const SizedBox(height: 8),
                      Text(
                        liveCustomer.followUpNote!,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppTheme.textPrimary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ] else ...[
              Text(
                'لم يتم تحديد موعد متابعة لهذا العميل بعد.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
            if (canEdit) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: _isProcessingFollowUp
                        ? null
                        : () => _openFollowUpDialog(liveCustomer),
                    icon: Icon(
                      hasFollowUp ? Icons.edit_calendar : Icons.add_alert,
                      size: 17,
                    ),
                    label: Text(hasFollowUp ? 'تعديل الموعد' : 'جدولة متابعة'),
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
                  if (hasFollowUp) ...[
                    OutlinedButton.icon(
                      onPressed: _isProcessingFollowUp
                          ? null
                          : () => _handleCompleteFollowUp(liveCustomer),
                      icon: Icon(
                        Icons.check_circle_outline,
                        size: 17,
                        color: Colors.green.shade700,
                      ),
                      label: Text(
                        'إتمام',
                        style: TextStyle(color: Colors.green.shade700),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: Colors.green.shade300),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isProcessingFollowUp
                          ? null
                          : () => _handleClearFollowUp(liveCustomer),
                      icon: Icon(
                        Icons.event_busy_outlined,
                        size: 17,
                        color: Colors.red.shade700,
                      ),
                      label: Text(
                        'إلغاء',
                        style: TextStyle(color: Colors.red.shade700),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: Colors.red.shade200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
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
      width: context.isMobile ? double.infinity : 300,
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

class _CompleteFollowUpResult {
  final String? note;
  const _CompleteFollowUpResult(this.note);
}

class _CompleteFollowUpDialog extends StatefulWidget {
  const _CompleteFollowUpDialog();

  @override
  State<_CompleteFollowUpDialog> createState() =>
      _CompleteFollowUpDialogState();
}

class _CompleteFollowUpDialogState extends State<_CompleteFollowUpDialog> {
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'إتمام المتابعة',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: TextFormField(
            controller: _noteController,
            maxLines: 3,
            maxLength: AppConstants.maxShortNoteLength,
            inputFormatters: [
              LengthLimitingTextInputFormatter(
                AppConstants.maxShortNoteLength,
              ),
            ],
            decoration: const InputDecoration(
              labelText: 'ملاحظة الإتمام (اختياري)',
              hintText: 'مثال: تم التواصل والعميل طلب عرض سعر محدث',
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              final trimmed = _noteController.text.trim();
              Navigator.of(context).pop(
                _CompleteFollowUpResult(trimmed.isEmpty ? null : trimmed),
              );
            },
            child: const Text('تأكيد الإتمام'),
          ),
        ],
      ),
    );
  }
}
