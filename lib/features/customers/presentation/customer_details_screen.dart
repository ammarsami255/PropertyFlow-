import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/shared_integration_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../core/widgets/whatsapp_logo_icon.dart';
import '../../auth/data/auth_repository.dart';
import '../../properties/data/shared_property_repository.dart';
import '../../properties/domain/shared_unit_model.dart';
import '../data/customer_repository.dart';
import '../domain/customer_model.dart';
import 'add_customer_dialog.dart';
import 'widgets/activity_timeline_section.dart';
import 'widgets/customer_contact_actions.dart';
import 'widgets/follow_up_dialog.dart';
import 'widgets/reassign_lead_dialog.dart';

class CustomerDetailsScreen extends ConsumerStatefulWidget {
  final Customer? customer;
  final String? customerId;

  const CustomerDetailsScreen({
    super.key,
    this.customer,
    this.customerId,
  }) : assert(
          customer != null || (customerId != null && customerId != ''),
          'Either customer or a non-empty customerId must be provided.',
        );

  @override
  ConsumerState<CustomerDetailsScreen> createState() =>
      _CustomerDetailsScreenState();
}

class _CustomerDetailsScreenState extends ConsumerState<CustomerDetailsScreen> {
  bool _isProcessingFollowUp = false;
  bool _isProcessingArchive = false;

  String? _resolvedForSalesId;
  String? _salesName;

  String get _effectiveCustomerId =>
      widget.customer?.id ?? widget.customerId ?? '';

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

  Future<void> _openEditDialog(Customer liveCustomer) async {
    if (liveCustomer.isArchived) {
      _showSnackBar(
        AppConstants.msgCannotEditArchived,
        backgroundColor: Colors.brown,
      );
      return;
    }
    await showDialog<bool>(
      context: context,
      builder: (_) => AddCustomerDialog(initialCustomer: liveCustomer),
    );
  }

  Future<void> _handleArchiveCustomer(Customer liveCustomer) async {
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
        AppConstants.msgArchivePermissionDenied,
        backgroundColor: Colors.red,
      );
      return;
    }

    final result = await showDialog<_ArchiveCustomerResult>(
      context: context,
      builder: (_) => _ArchiveCustomerDialog(customerName: liveCustomer.name),
    );
    if (result == null || !mounted) return;

    setState(() => _isProcessingArchive = true);
    try {
      await ref.read(customerRepositoryProvider).archiveCustomer(
            customer: liveCustomer,
            actorId: currentUser.uid,
            actorName: CustomerRepository.actorNameFor(currentUser),
            reason: result.reason,
          );
      _showSnackBar(
        AppConstants.msgCustomerArchived,
        backgroundColor: Colors.brown.shade700,
      );
    } on FormatException catch (e) {
      _showSnackBar(e.message, backgroundColor: Colors.red);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        _showSnackBar(
          AppConstants.msgArchivePermissionDenied,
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
      if (mounted) setState(() => _isProcessingArchive = false);
    }
  }

  Future<void> _handleRestoreCustomer(Customer liveCustomer) async {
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
        AppConstants.msgArchivePermissionDenied,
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
            'استرجاع العميل',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text(
            'هل تريد استرجاع العميل "${liveCustomer.name}" إلى قائمة العملاء النشطين؟',
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('استرجاع'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isProcessingArchive = true);
    try {
      await ref.read(customerRepositoryProvider).restoreCustomer(
            customer: liveCustomer,
            actorId: currentUser.uid,
            actorName: CustomerRepository.actorNameFor(currentUser),
          );
      _showSnackBar(
        AppConstants.msgCustomerRestored,
        backgroundColor: Colors.teal.shade700,
      );
    } on FormatException catch (e) {
      _showSnackBar(e.message, backgroundColor: Colors.red);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        _showSnackBar(
          AppConstants.msgArchivePermissionDenied,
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
      if (mounted) setState(() => _isProcessingArchive = false);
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

    // [SEC-09] & [SEC-17]: Watch live customer document by ID
    final customerAsync =
        ref.watch(customerByIdProvider(_effectiveCustomerId));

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
                            customerByIdProvider(_effectiveCustomerId),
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
        final isArchived = liveCustomer.isArchived;

        final displayStatus = liveCustomer.status;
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
                if (canEdit || canReassign)
                  PopupMenuButton<String>(
                    tooltip: 'خيارات العميل',
                    enabled: !_isProcessingArchive,
                    onSelected: (value) {
                      switch (value) {
                        case 'edit':
                          _openEditDialog(liveCustomer);
                          break;
                        case 'reassign':
                          _openReassignDialog(liveCustomer);
                          break;
                        case 'archive':
                          _handleArchiveCustomer(liveCustomer);
                          break;
                        case 'restore':
                          _handleRestoreCustomer(liveCustomer);
                          break;
                      }
                    },
                    itemBuilder: (ctx) => [
                      if (canEdit && !isArchived)
                        const PopupMenuItem<String>(
                          value: 'edit',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.edit_outlined, size: 20),
                              SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'تعديل بيانات العميل',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (canReassign)
                        const PopupMenuItem<String>(
                          value: 'reassign',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.swap_horiz, size: 20),
                              SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'نقل العميل',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (canEdit && !isArchived)
                        PopupMenuItem<String>(
                          value: 'archive',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.archive_outlined,
                                size: 20,
                                color: Colors.brown.shade700,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'أرشفة العميل',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: Colors.brown.shade800),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (canEdit && isArchived)
                        const PopupMenuItem<String>(
                          value: 'restore',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.unarchive_outlined,
                                size: 20,
                                color: Colors.teal,
                              ),
                              SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'استرجاع العميل',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: Colors.teal),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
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
                      if (isArchived) ...[
                        _buildArchivedBanner(
                          liveCustomer,
                          canRestore: canEdit,
                          dateFormatter: dateFormatter,
                        ),
                        const SizedBox(height: 16),
                      ],
                      // Main customer info card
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
                                            canLogActivity:
                                                canEdit && !isArchived,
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

                                _DeletedUnitNotice(customer: liveCustomer),

                                // Lost Reason Display
                                if (liveCustomer.status ==
                                        AppConstants.statusLost ||
                                    liveCustomer.lostReason != null) ...[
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
                                Text(
                                  '${NumberFormat('#,###.##').format(liveCustomer.price)} ${AppConstants.currency}',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                                const SizedBox(height: 22),

                                // Notes Section
                                Text(
                                  'الملاحظات',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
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
                              ],
                            ),
                          ),
                      ),

                      const SizedBox(height: 16),

                      // Follow-up Card
                      _buildFollowUpCard(
                        context,
                        liveCustomer: liveCustomer,
                        canEdit: canEdit && !isArchived,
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
                            canAddActivity: canEdit && !isArchived,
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
          if (hasSource && source == AppConstants.leadSourceWhatsapp)
            const WhatsappLogoIcon(size: 20)
          else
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

  Widget _buildArchivedBanner(
    Customer liveCustomer, {
    required bool canRestore,
    required DateFormat dateFormatter,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.brown.shade300),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.archive_outlined,
                color: Colors.brown.shade700,
                size: 22,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppConstants.msgArchivedBanner,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.brown.shade900,
                      ),
                    ),
                    if (liveCustomer.archivedAt != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'تاريخ الأرشفة: ${dateFormatter.format(liveCustomer.archivedAt!.toLocal())}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.brown.shade700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (canRestore)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
              onPressed: _isProcessingArchive
                  ? null
                  : () => _handleRestoreCustomer(liveCustomer),
              icon: const Icon(Icons.unarchive_outlined, size: 18),
              label: const Text('استرجاع'),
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

class _DeletedUnitNotice extends ConsumerWidget {
  final Customer customer;

  const _DeletedUnitNotice({required this.customer});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targetUnitId = customer.unitId?.trim() ?? '';
    if (targetUnitId.isEmpty) {
      return const SizedBox.shrink();
    }

    final sharedUnitsAsync = ref.watch(sharedUnitsStreamProvider);
    final units = sharedUnitsAsync.valueOrNull;
    if (units == null || units.isEmpty) {
      return const SizedBox.shrink();
    }

    final targetProjectId = customer.projectId?.trim() ?? '';
    final sourceMatches = <SharedUnitModel>[];
    final fallbackIdMatches = <SharedUnitModel>[];

    for (final u in units) {
      final matchesProject = targetProjectId.isEmpty ||
          u.sourceProjectId.isEmpty ||
          u.sourceProjectId == targetProjectId;
      if (!matchesProject) continue;

      if (u.sourceUnitId.isNotEmpty && u.sourceUnitId == targetUnitId) {
        sourceMatches.add(u);
      } else if (u.id == targetUnitId) {
        fallbackIdMatches.add(u);
      }
    }

    final candidates =
        sourceMatches.isNotEmpty ? sourceMatches : fallbackIdMatches;
    final hasDeletedMatch = candidates.any((u) => u.isDeleted);

    if (!hasDeletedMatch) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.shade300),
        ),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Colors.red.shade700,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                SharedIntegrationConstants.msgUnitDeletedByDeveloper,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.red.shade900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArchiveCustomerResult {
  final String? reason;
  const _ArchiveCustomerResult(this.reason);
}

class _ArchiveCustomerDialog extends StatefulWidget {
  final String customerName;
  const _ArchiveCustomerDialog({required this.customerName});

  @override
  State<_ArchiveCustomerDialog> createState() => _ArchiveCustomerDialogState();
}

class _ArchiveCustomerDialogState extends State<_ArchiveCustomerDialog> {
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.archive_outlined, color: Colors.brown),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'أرشفة العميل',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'هل تريد نقل العميل "${widget.customerName}" إلى الأرشيف؟\nلن يتم حذف البيانات أو السجل أو حماية رقم الهاتف، ويمكنك استرجاع العميل في أي وقت.',
                style: const TextStyle(height: 1.5),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _reasonController,
                maxLines: 2,
                maxLength: AppConstants.maxShortNoteLength,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(
                    AppConstants.maxShortNoteLength,
                  ),
                ],
                decoration: const InputDecoration(
                  labelText: 'سبب الأرشفة (اختياري)',
                  hintText: 'مثال: العميل أجّل الشراء للعام القادم',
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.brown),
            onPressed: () {
              final trimmed = _reasonController.text.trim();
              Navigator.of(context).pop(
                _ArchiveCustomerResult(trimmed.isEmpty ? null : trimmed),
              );
            },
            child: const Text('تأكيد الأرشفة'),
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
