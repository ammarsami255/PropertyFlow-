import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/phone_utils.dart';
import '../../../../core/utils/responsive_utils.dart';
import '../../../../core/widgets/whatsapp_logo_icon.dart';
import '../../../auth/data/auth_repository.dart';
import '../../data/customer_repository.dart';
import '../../domain/customer_model.dart';

enum _ContactChannel { call, whatsapp }

/// Reusable customer contact action buttons (Call, WhatsApp, Copy Phone).
///
/// Clicking Call or WhatsApp NEVER automatically logs a `call` or `whatsapp`
/// activity. When [canLogActivity] is true and external launch succeeds, an
/// opt-in SnackBar action lets the user explicitly record either a confirmed
/// contact (`call`/`whatsapp`) or an unconfirmed attempt
/// (`call_attempt`/`whatsapp_attempt`).
class CustomerContactActions extends ConsumerStatefulWidget {
  final Customer customer;
  final bool compact;
  final bool canLogActivity;
  final Future<bool> Function(Uri uri)? onLaunchUri;
  final Future<void> Function(String text)? onCopyText;

  const CustomerContactActions({
    super.key,
    required this.customer,
    this.compact = false,
    this.canLogActivity = false,
    this.onLaunchUri,
    this.onCopyText,
  });

  @override
  ConsumerState<CustomerContactActions> createState() =>
      _CustomerContactActionsState();
}

class _CustomerContactActionsState
    extends ConsumerState<CustomerContactActions> {
  static bool _isDialogOpen = false;
  bool _isLaunching = false;

  String? get _resolvedValidPhoneSource {
    if (PhoneUtils.isValidEgyptianPhone(widget.customer.phone)) {
      return widget.customer.phone;
    }
    if (PhoneUtils.isValidEgyptianPhone(widget.customer.phoneNormalized)) {
      return widget.customer.phoneNormalized;
    }
    return null;
  }

  String get _copyablePhoneText {
    final validSource = _resolvedValidPhoneSource;
    if (validSource != null) {
      return PhoneUtils.toLocalDisplay(validSource);
    }
    return widget.customer.phone.trim();
  }

  Future<bool> _launch(Uri uri) async {
    if (widget.onLaunchUri != null) {
      return widget.onLaunchUri!(uri);
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _copy(String text) async {
    if (widget.onCopyText != null) {
      await widget.onCopyText!(text);
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
  }

  void _showSnackBar(
    String message, {
    Color backgroundColor = AppTheme.primaryColor,
    SnackBarAction? action,
    Duration duration = const Duration(seconds: 4),
  }) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        action: action,
        duration: duration,
      ),
    );
  }

  Future<void> _handleCall() async {
    if (_isLaunching) return;
    final source = _resolvedValidPhoneSource;
    final telUri = PhoneUtils.buildTelUri(source);
    if (telUri == null) return;

    _isLaunching = true;
    bool launched;
    try {
      launched = await _launch(telUri);
    } catch (_) {
      launched = false;
    } finally {
      _isLaunching = false;
    }

    if (!mounted) return;
    if (!launched) {
      _showSnackBar(
        'تعذر فتح تطبيق الاتصال على هذا الجهاز',
        backgroundColor: Colors.red.shade700,
      );
      return;
    }

    _promptLogOutcomeIfAllowed(_ContactChannel.call);
  }

  Future<void> _handleWhatsApp() async {
    if (_isLaunching) return;
    final source = _resolvedValidPhoneSource;
    if (source == null) return;

    final message = PhoneUtils.buildWhatsAppMessage(
      customerName: widget.customer.name,
      projectName: widget.customer.projectName,
      unitName: widget.customer.unitName,
    );
    final waUri = PhoneUtils.buildWhatsAppUri(
      phone: source,
      message: message,
    );
    if (waUri == null) return;

    _isLaunching = true;
    bool launched;
    try {
      launched = await _launch(waUri);
    } catch (_) {
      launched = false;
    } finally {
      _isLaunching = false;
    }

    if (!mounted) return;
    if (!launched) {
      final displayPhone = PhoneUtils.toLocalDisplay(source);
      final fallbackText = '$displayPhone\n$message';
      bool copied = false;
      try {
        await _copy(fallbackText);
        copied = true;
      } catch (_) {
        copied = false;
      }
      if (!mounted) return;
      _showSnackBar(
        copied
            ? 'تعذر فتح واتساب. تم نسخ الرقم والرسالة إلى الحافظة.'
            : 'تعذر فتح واتساب أو نسخ الرسالة تلقائياً. يرجى نسخ الرقم يدوياً.',
        backgroundColor: copied ? Colors.orange.shade800 : Colors.red.shade700,
        duration: const Duration(seconds: 5),
      );
      return;
    }

    _promptLogOutcomeIfAllowed(_ContactChannel.whatsapp);
  }

  Future<void> _handleCopyPhone() async {
    final text = _copyablePhoneText;
    if (text.isEmpty) return;

    try {
      await _copy(text);
    } catch (_) {
      if (!mounted) return;
      _showSnackBar(
        AppConstants.msgGenericError,
        backgroundColor: Colors.red.shade700,
      );
      return;
    }

    if (!mounted) return;
    _showSnackBar('تم نسخ رقم الهاتف');
  }

  void _promptLogOutcomeIfAllowed(_ContactChannel channel) {
    final currentUser = ref.read(currentUserProfileProvider).valueOrNull;
    if (!widget.canLogActivity ||
        currentUser == null ||
        !currentUser.isActive) {
      return;
    }

    final promptText = channel == _ContactChannel.call
        ? 'تم فتح تطبيق الاتصال — هل تريد تسجيل النتيجة؟'
        : 'تم فتح واتساب — هل تريد تسجيل النتيجة؟';

    _showSnackBar(
      promptText,
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
        label: 'تسجيل النتيجة',
        textColor: Colors.white,
        onPressed: () {
          if (!mounted) return;
          _openOutcomeDialog(channel);
        },
      ),
    );
  }

  Future<void> _openOutcomeDialog(_ContactChannel channel) async {
    if (_isDialogOpen || !mounted) return;

    final currentUser = ref.read(currentUserProfileProvider).valueOrNull;
    if (!widget.canLogActivity ||
        currentUser == null ||
        !currentUser.isActive) {
      return;
    }

    if (!currentUser.isAdmin && widget.customer.salesId != currentUser.uid) {
      _showSnackBar(
        AppConstants.msgLeadReassignedAway,
        backgroundColor: Colors.red.shade700,
      );
      return;
    }

    _isDialogOpen = true;
    try {
      final messenger = ScaffoldMessenger.of(context);
      final savedType = await showDialog<String>(
        context: context,
        builder: (_) => _ContactOutcomeDialog(
          customer: widget.customer,
          channel: channel,
        ),
      );
      if (savedType == null || !mounted) return;

      final isAttempt = savedType == AppConstants.activityCallAttempt ||
          savedType == AppConstants.activityWhatsappAttempt;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isAttempt
                ? 'تم تسجيل محاولة التواصل في سجل الأنشطة'
                : 'تم تسجيل التواصل الفعلي في سجل الأنشطة',
          ),
          backgroundColor: AppTheme.primaryColor,
        ),
      );
    } finally {
      _isDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep profile stream active so opt-in logging checks always read live state.
    ref.watch(currentUserProfileProvider);

    final hasValidPhone = _resolvedValidPhoneSource != null;
    final hasCopyablePhone = _copyablePhoneText.isNotEmpty;

    if (widget.compact) {
      return _buildCompactActions(
        hasValidPhone: hasValidPhone,
        hasCopyablePhone: hasCopyablePhone,
      );
    }

    return _buildFullActions(
      hasValidPhone: hasValidPhone,
      hasCopyablePhone: hasCopyablePhone,
    );
  }

  Widget _buildCompactActions({
    required bool hasValidPhone,
    required bool hasCopyablePhone,
  }) {
    final disabledTooltip = 'رقم الهاتف غير صالح';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.phone_outlined, size: 18),
          tooltip: hasValidPhone ? 'اتصال' : disabledTooltip,
          color: AppTheme.primaryColor,
          disabledColor: Colors.grey.shade400,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(6),
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          onPressed: hasValidPhone ? _handleCall : null,
        ),
        IconButton(
          icon: WhatsappLogoIcon(size: 18, disabled: !hasValidPhone),
          tooltip: hasValidPhone ? 'واتساب' : disabledTooltip,
          color: Colors.green.shade700,
          disabledColor: Colors.grey.shade400,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(6),
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          onPressed: hasValidPhone ? _handleWhatsApp : null,
        ),
        IconButton(
          icon: const Icon(Icons.copy_outlined, size: 17),
          tooltip: hasCopyablePhone ? 'نسخ الرقم' : 'لا يوجد رقم هاتف',
          color: Colors.blueGrey.shade700,
          disabledColor: Colors.grey.shade400,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(6),
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          onPressed: hasCopyablePhone ? _handleCopyPhone : null,
        ),
      ],
    );
  }

  Widget _buildFullActions({
    required bool hasValidPhone,
    required bool hasCopyablePhone,
  }) {
    final callButton = OutlinedButton.icon(
      onPressed: hasValidPhone ? _handleCall : null,
      icon: const Icon(Icons.phone_outlined, size: 17),
      label: const Text('اتصال'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppTheme.primaryColor,
        side: BorderSide(
          color: hasValidPhone ? AppTheme.primaryColor : AppTheme.borderColor,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(0, 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );

    final whatsappButton = OutlinedButton.icon(
      onPressed: hasValidPhone ? _handleWhatsApp : null,
      icon: WhatsappLogoIcon(size: 17, disabled: !hasValidPhone),
      label: const Text('واتساب'),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.green.shade700,
        side: BorderSide(
          color: hasValidPhone ? Colors.green.shade600 : AppTheme.borderColor,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(0, 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );

    final copyButton = OutlinedButton.icon(
      onPressed: hasCopyablePhone ? _handleCopyPhone : null,
      icon: const Icon(Icons.copy_outlined, size: 16),
      label: const Text('نسخ الرقم'),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.blueGrey.shade700,
        side: BorderSide(
          color:
              hasCopyablePhone ? Colors.blueGrey.shade300 : AppTheme.borderColor,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(0, 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        Tooltip(
          message: hasValidPhone ? 'اتصال بالعميل' : 'رقم الهاتف غير صالح',
          child: callButton,
        ),
        Tooltip(
          message: hasValidPhone ? 'مراسلة عبر واتساب' : 'رقم الهاتف غير صالح',
          child: whatsappButton,
        ),
        Tooltip(
          message: hasCopyablePhone ? 'نسخ رقم الهاتف' : 'لا يوجد رقم هاتف',
          child: copyButton,
        ),
      ],
    );
  }
}

class _ContactOutcomeDialog extends ConsumerStatefulWidget {
  final Customer customer;
  final _ContactChannel channel;

  const _ContactOutcomeDialog({
    required this.customer,
    required this.channel,
  });

  @override
  ConsumerState<_ContactOutcomeDialog> createState() =>
      _ContactOutcomeDialogState();
}

class _ContactOutcomeDialogState
    extends ConsumerState<_ContactOutcomeDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _summaryController;

  // Default to unconfirmed attempt so users never accidentally log confirmed contact.
  bool _isConfirmedContact = false;
  bool _isSubmitting = false;
  String? _errorMessage;

  String get _defaultConfirmedSummary =>
      widget.channel == _ContactChannel.call
          ? 'تم الاتصال والتحدث مع العميل'
          : 'تم التواصل مع العميل عبر واتساب';

  String get _defaultAttemptSummary =>
      widget.channel == _ContactChannel.call
          ? 'محاولة اتصال - لم يؤكد الرد'
          : 'محاولة تواصل عبر واتساب - لم يؤكد الإرسال أو الرد';

  String get _selectedActivityType {
    if (widget.channel == _ContactChannel.call) {
      return _isConfirmedContact
          ? AppConstants.activityCall
          : AppConstants.activityCallAttempt;
    }
    return _isConfirmedContact
        ? AppConstants.activityWhatsapp
        : AppConstants.activityWhatsappAttempt;
  }

  @override
  void initState() {
    super.initState();
    _summaryController = TextEditingController(text: _defaultAttemptSummary);
  }

  @override
  void dispose() {
    _summaryController.dispose();
    super.dispose();
  }

  void _selectOutcome(bool isConfirmed) {
    if (_isSubmitting || _isConfirmedContact == isConfirmed) return;
    final currentText = _summaryController.text.trim();
    final previousDefault = _isConfirmedContact
        ? _defaultConfirmedSummary
        : _defaultAttemptSummary;
    final nextDefault =
        isConfirmed ? _defaultConfirmedSummary : _defaultAttemptSummary;

    setState(() {
      _isConfirmedContact = isConfirmed;
      _errorMessage = null;
      if (currentText.isEmpty || currentText == previousDefault) {
        _summaryController.text = nextDefault;
      }
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    if (widget.customer.id.trim().isEmpty) {
      setState(() => _errorMessage = AppConstants.msgCustomerNotFound);
      return;
    }

    final currentUser = ref.read(currentUserProfileProvider).valueOrNull;
    if (currentUser == null || !currentUser.isActive) {
      setState(() => _errorMessage = AppConstants.msgAccountDisabled);
      return;
    }

    if (!currentUser.isAdmin && widget.customer.salesId != currentUser.uid) {
      setState(() => _errorMessage = AppConstants.msgLeadReassignedAway);
      return;
    }

    final activityType = _selectedActivityType;
    final summary = _summaryController.text.trim();

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(customerRepositoryProvider).addManualActivity(
            customer: widget.customer,
            type: activityType,
            summary: summary,
            actorId: currentUser.uid,
            actorName: CustomerRepository.actorNameFor(currentUser),
          );
      if (!mounted) return;
      Navigator.of(context).pop(activityType);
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
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCall = widget.channel == _ContactChannel.call;
    final isMobile = context.isMobile;
    final title = isCall ? 'تسجيل نتيجة الاتصال' : 'تسجيل نتيجة واتساب';
    final confirmedSubtitle = isCall
        ? 'تم التحدث مع العميل'
        : 'تم التواصل مع العميل / رد العميل';
    final attemptSubtitle = isCall
        ? 'تم فتح الاتصال / لا يرد / لم يؤكد الرد'
        : 'تم فتح واتساب / لم يؤكد الإرسال أو الرد';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !_isSubmitting,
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
                ResponsiveUtils.getDialogConstraints(context, maxWidth: 460),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(isMobile ? 18 : 24),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        isCall
                            ? const Icon(
                                Icons.phone_outlined,
                                color: AppTheme.primaryColor,
                              )
                            : const WhatsappLogoIcon(size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            title,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'تجاهل',
                          onPressed: _isSubmitting
                              ? null
                              : () => Navigator.of(context).pop(null),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.customer.name,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const Divider(height: 20),
                    _buildOutcomeOption(
                      selected: _isConfirmedContact,
                      color: isCall
                          ? AppTheme.primaryColor
                          : Colors.green.shade700,
                      icon: isCall
                          ? Icons.phone_in_talk_outlined
                          : Icons.chat_outlined,
                      title: 'تواصل فعلي مؤكد',
                      subtitle: confirmedSubtitle,
                      onTap: () => _selectOutcome(true),
                    ),
                    const SizedBox(height: 8),
                    _buildOutcomeOption(
                      selected: !_isConfirmedContact,
                      color: isCall ? Colors.blueGrey : Colors.teal,
                      icon: isCall
                          ? Icons.phone_missed_outlined
                          : Icons.mark_chat_unread_outlined,
                      title: 'محاولة تواصل فقط (لم يُؤكد)',
                      subtitle: attemptSubtitle,
                      onTap: () => _selectOutcome(false),
                    ),
                    const SizedBox(height: 14),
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
                        labelText: 'ملخص / ملاحظة',
                        hintText: 'اكتب تفاصيل التواصل أو المحاولة...',
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return AppConstants.msgInvalidActivitySummary;
                        }
                        if (val.trim().length >
                            AppConstants.maxActivitySummaryLength) {
                          return AppConstants.msgTextTooLong;
                        }
                        return null;
                      },
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => Navigator.of(context).pop(null),
                          child: const Text('تجاهل'),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          onPressed: _isSubmitting ? null : _submit,
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('حفظ النتيجة'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOutcomeOption({
    required bool selected,
    required Color color,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? color.withValues(alpha: 0.08) : Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _isSubmitting ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? color : AppTheme.borderColor,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 20,
                color: selected ? color : Colors.grey.shade500,
              ),
              const SizedBox(width: 10),
              Icon(icon, size: 19, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                        color: selected ? color : AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
