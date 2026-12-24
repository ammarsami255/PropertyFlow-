import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_model.dart';
import '../../auth/presentation/login_screen.dart';
import '../../company/domain/company_model.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  bool _isEditingName = false;
  bool _isSavingName = false;
  bool _isSendingReset = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _startEditing(AppUser user) {
    _nameController.text = user.name;
    setState(() => _isEditingName = true);
  }

  void _cancelEditing() {
    setState(() => _isEditingName = false);
  }

  Future<void> _saveName(AppUser user) async {
    if (!_formKey.currentState!.validate()) return;

    final newName = _nameController.text.trim();
    if (newName == user.name.trim()) {
      setState(() => _isEditingName = false);
      return;
    }

    setState(() => _isSavingName = true);
    try {
      await ref.read(authRepositoryProvider).updateUserName(
            uid: user.uid,
            name: newName,
          );

      if (!mounted) return;
      setState(() => _isEditingName = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث الاسم بنجاح'),
          backgroundColor: AppTheme.primaryColor,
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Colors.red,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(AppConstants.msgGenericError),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSavingName = false);
    }
  }

  Future<void> _copyCompanyId(String companyId) async {
    await Clipboard.setData(ClipboardData(text: companyId));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم نسخ معرّف الشركة'),
        backgroundColor: AppTheme.primaryColor,
      ),
    );
  }

  Future<void> _sendPasswordReset(AppUser user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('إعادة تعيين كلمة المرور'),
          content: Text(
            'سيتم إرسال رابط إعادة تعيين كلمة المرور إلى البريد الإلكتروني:\n${user.email}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إرسال الرابط'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSendingReset = true);
    try {
      await ref.read(authRepositoryProvider).sendPasswordResetEmail(user.email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إرسال رابط إعادة تعيين كلمة المرور إلى بريدك الإلكتروني'),
          backgroundColor: AppTheme.primaryColor,
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Colors.red,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(AppConstants.msgGenericError),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSendingReset = false);
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تسجيل الخروج'),
          content: const Text('هل أنت متأكد من رغبتك في تسجيل الخروج؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('خروج'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      await ref.read(authRepositoryProvider).signOut();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  String _initialsFor(String name, String email) {
    final source = name.trim().isNotEmpty ? name.trim() : email.trim();
    if (source.isEmpty) return '';

    final parts = source.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '';

    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(parts.first);
    if (hasArabic) {
      return String.fromCharCode(parts.first.runes.first);
    }

    if (parts.length >= 2 && name.trim().isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts.first[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentUserProfileProvider);
    final companyAsync = ref.watch(currentCompanyProvider);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: AppBar(
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.account_circle_outlined, color: AppTheme.primaryColor),
              SizedBox(width: 8),
              Text('حسابي'),
            ],
          ),
        ),
        body: profileAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 48, color: Colors.red.shade400),
                  const SizedBox(height: 12),
                  const Text(
                    'تعذر تحميل بيانات الحساب، يرجى المحاولة مرة أخرى.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => ref.invalidate(currentUserProfileProvider),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          ),
          data: (user) {
            if (user == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person_off_outlined, size: 48, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      const Text('لا توجد بيانات حساب متاحة حالياً'),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.of(context).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const LoginScreen()),
                            (route) => false,
                          );
                        },
                        child: const Text('العودة لتسجيل الدخول'),
                      ),
                    ],
                  ),
                ),
              );
            }

            final isMobile = context.isMobile;
            return SingleChildScrollView(
              padding: context.screenPadding,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeaderCard(user, isMobile),
                      const SizedBox(height: 16),
                      _buildPersonalInfoCard(user),
                      const SizedBox(height: 16),
                      _buildCompanyCard(user, companyAsync),
                      const SizedBox(height: 16),
                      _buildSecurityCard(user),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeaderCard(AppUser user, bool isMobile) {
    final initials = _initialsFor(user.name, user.email);
    final displayName = user.name.trim().isNotEmpty ? user.name.trim() : user.email;
    final statusColor = user.isActive ? Colors.green.shade700 : Colors.red.shade700;
    final statusBg = user.isActive ? Colors.green.shade50 : Colors.red.shade50;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 16 : 24),
        child: Row(
          children: [
            CircleAvatar(
              radius: isMobile ? 28 : 34,
              backgroundColor: AppTheme.primaryColor.withOpacity(0.12),
              child: initials.isNotEmpty
                  ? Text(
                      initials,
                      style: TextStyle(
                        fontSize: isMobile ? 20 : 24,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    )
                  : Icon(
                      Icons.person,
                      size: isMobile ? 28 : 34,
                      color: AppTheme.primaryColor,
                    ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user.email,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _buildBadge(
                        label: AppConstants.roleLabel(user.role),
                        textColor: AppTheme.primaryColor,
                        bgColor: AppTheme.primaryLight.withOpacity(0.14),
                        icon: user.isAdmin ? Icons.admin_panel_settings_outlined : Icons.badge_outlined,
                      ),
                      _buildBadge(
                        label: user.isActive ? 'حساب نشط' : 'حساب متوقف',
                        textColor: statusColor,
                        bgColor: statusBg,
                        icon: user.isActive ? Icons.verified_user_outlined : Icons.block_outlined,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge({
    required String label,
    required Color textColor,
    required Color bgColor,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalInfoCard(AppUser user) {
    final joinDate = DateFormat('yyyy/MM/dd').format(user.createdAt);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.person_outline, color: AppTheme.primaryColor, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'البيانات الشخصية',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                if (!_isEditingName)
                  TextButton.icon(
                    onPressed: () => _startEditing(user),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('تعديل الاسم'),
                  )
                else
                  TextButton(
                    onPressed: _isSavingName ? null : _cancelEditing,
                    child: const Text('إلغاء'),
                  ),
              ],
            ),
            const Divider(height: 24),

            if (_isEditingName) ...[
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _nameController,
                      enabled: !_isSavingName,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الكامل *',
                        prefixIcon: Icon(Icons.badge_outlined, size: 20),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return AppConstants.msgRequiredField;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ElevatedButton.icon(
                        onPressed: _isSavingName ? null : () => _saveName(user),
                        icon: _isSavingName
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.save_outlined, size: 18),
                        label: const Text('حفظ التغييرات'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ] else ...[
              _buildInfoRow(
                icon: Icons.badge_outlined,
                label: 'الاسم',
                value: user.name.trim().isNotEmpty ? user.name.trim() : 'غير محدد',
              ),
              const SizedBox(height: 14),
            ],

            _buildInfoRow(
              icon: Icons.email_outlined,
              label: 'البريد الإلكتروني',
              value: user.email,
              isLtr: true,
            ),
            const SizedBox(height: 14),
            _buildInfoRow(
              icon: Icons.security_outlined,
              label: 'الدور الوظيفي',
              value: AppConstants.roleLabel(user.role),
            ),
            const SizedBox(height: 14),
            _buildInfoRow(
              icon: Icons.verified_user_outlined,
              label: 'حالة الحساب',
              value: user.isActive ? 'نشط' : 'متوقف',
            ),
            const SizedBox(height: 14),
            _buildInfoRow(
              icon: Icons.calendar_today_outlined,
              label: 'تاريخ الانضمام',
              value: joinDate,
              isLtr: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompanyCard(AppUser user, AsyncValue<Company?> companyAsync) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.business_outlined, color: AppTheme.primaryColor, size: 22),
                const SizedBox(width: 8),
                Text(
                  'بيانات الشركة',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const Divider(height: 24),
            companyAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              ),
              error: (_, __) => const Text(
                'تعذر تحميل اسم الشركة حالياً.',
                style: TextStyle(color: AppTheme.textSecondary),
              ),
              data: (company) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildInfoRow(
                    icon: Icons.apartment_outlined,
                    label: 'اسم الشركة',
                    value: company != null && company.name.trim().isNotEmpty
                        ? company.name.trim()
                        : 'غير متوفر',
                  ),
                  if (company != null) ...[
                    const SizedBox(height: 14),
                    _buildInfoRow(
                      icon: Icons.check_circle_outline,
                      label: 'حالة الشركة',
                      value: company.isActive ? 'نشطة' : 'غير نشطة',
                    ),
                  ],
                ],
              ),
            ),
            if (user.companyId.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(Icons.tag_outlined, size: 18, color: AppTheme.textSecondary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'معرّف الشركة',
                          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(
                          user.companyId,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'نسخ معرّف الشركة',
                    icon: const Icon(Icons.copy_outlined, size: 18, color: AppTheme.primaryColor),
                    onPressed: () => _copyCompanyId(user.companyId),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSecurityCard(AppUser user) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.lock_outline, color: AppTheme.primaryColor, size: 22),
                const SizedBox(width: 8),
                Text(
                  'الأمان والجلسة',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const Divider(height: 24),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primaryLight.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.password_outlined, color: AppTheme.primaryColor, size: 20),
              ),
              title: const Text(
                'إعادة تعيين كلمة المرور',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'إرسال رابط تغيير كلمة المرور إلى بريدك الإلكتروني',
                style: TextStyle(fontSize: 12),
              ),
              trailing: _isSendingReset
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.chevron_left),
              onTap: _isSendingReset ? null : () => _sendPasswordReset(user),
            ),
            const Divider(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.logout, color: Colors.red.shade700, size: 20),
              ),
              title: Text(
                'تسجيل الخروج',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Colors.red.shade700,
                ),
              ),
              subtitle: const Text(
                'إنهاء الجلسة الحالية والعودة لشاشة الدخول',
                style: TextStyle(fontSize: 12),
              ),
              trailing: Icon(Icons.chevron_left, color: Colors.red.shade400),
              onTap: _logout,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    bool isLtr = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: AppTheme.textSecondary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                textDirection: isLtr ? TextDirection.ltr : TextDirection.rtl,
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
    );
  }
}
