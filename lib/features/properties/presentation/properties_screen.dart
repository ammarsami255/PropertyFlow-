import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/shared_integration_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../data/property_repository.dart';
import '../data/shared_property_repository.dart';
import '../domain/property_models.dart';
import '../domain/shared_unit_model.dart';

class PropertiesScreen extends ConsumerStatefulWidget {
  final bool readOnly;

  const PropertiesScreen({
    super.key,
    this.readOnly = false,
  });

  @override
  ConsumerState<PropertiesScreen> createState() => _PropertiesScreenState();
}

class _PropertiesScreenState extends ConsumerState<PropertiesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  bool get _isReadOnly {
    if (widget.readOnly) return true;
    final user = ref.read(currentUserProfileProvider).valueOrNull;
    return !(user != null && user.isAdmin && user.isActive);
  }

  Future<void> _openAddProjectDialog() async {
    if (_isReadOnly) return;
    final nameCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('إضافة مشروع عقاري جديد'),
          content: ConstrainedBox(
            constraints: ResponsiveUtils.getDialogConstraints(context, maxWidth: 440),
            child: Form(
              key: formKey,
              child: TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم المشروع *'),
                validator: (v) => v?.trim().isEmpty == true ? AppConstants.msgRequiredField : null,
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final user = ref.read(currentUserProfileProvider).value;
                if (user == null) return;

                await ref.read(propertyRepositoryProvider).addProject(
                      companyId: user.companyId,
                      name: nameCtrl.text,
                    );
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تمت إضافة المشروع بنجاح')),
                  );
                }
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddUnitDialog(List<Project> projects) async {
    if (_isReadOnly) return;
    if (projects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يجب إضافة مشروع أولاً قبل إضافة الوحدات')),
      );
      return;
    }

    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    Project selectedProject = projects.first;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('إضافة وحدة جديدة'),
            content: ConstrainedBox(
              constraints: ResponsiveUtils.getDialogConstraints(context, maxWidth: 440),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<Project>(
                      value: selectedProject,
                      decoration: const InputDecoration(labelText: 'المشروع التابع له *'),
                      items: projects
                          .map((p) => DropdownMenuItem(value: p, child: Text(p.name)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedProject = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم/رقم الوحدة *',
                        hintText: 'مثال: شقة 101 أو فيلا 5',
                      ),
                      validator: (v) => v?.trim().isEmpty == true ? AppConstants.msgRequiredField : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: priceCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'السعر الافتراضي للوحدة *',
                        suffixText: AppConstants.currency,
                      ),
                      validator: (v) => v?.trim().isEmpty == true ? AppConstants.msgRequiredField : null,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
              ElevatedButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final user = ref.read(currentUserProfileProvider).value;
                  if (user == null) return;

                  final price = double.tryParse(priceCtrl.text.replaceAll(',', '').trim()) ?? 0.0;

                  await ref.read(propertyRepositoryProvider).addUnit(
                        companyId: user.companyId,
                        projectId: selectedProject.id,
                        projectName: selectedProject.name,
                        name: nameCtrl.text,
                        price: price,
                      );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تمت إضافة الوحدة بنجاح')),
                    );
                  }
                },
                child: const Text('إضافة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProfileProvider).valueOrNull;
    final effectiveReadOnly = widget.readOnly ||
        !(currentUser != null && currentUser.isAdmin && currentUser.isActive);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.domain_verification, color: AppTheme.primaryColor, size: 28),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'المشاريع والوحدات العقارية',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                ],
              ),
              if (effectiveReadOnly)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppTheme.primaryColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.visibility_outlined, size: 16, color: AppTheme.primaryColor),
                      SizedBox(width: 6),
                      Text(
                        'عرض فقط',
                        style: TextStyle(
                          color: AppTheme.primaryColor,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add_business, size: 18),
                      label: const Text('إضافة مشروع محلي'),
                      onPressed: _openAddProjectDialog,
                    ),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.meeting_room_outlined, size: 18),
                      label: const Text('إضافة وحدة محلية'),
                      onPressed: () {
                        final projects = ref.read(projectsProvider).value ?? [];
                        _openAddUnitDialog(projects);
                      },
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Navigation Tabs
          Container(
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: TabBar(
              controller: _tabController,
              labelColor: AppTheme.primaryColor,
              unselectedLabelColor: Colors.grey.shade700,
              indicatorColor: AppTheme.primaryColor,
              indicatorWeight: 3,
              tabs: const [
                Tab(
                  icon: Icon(Icons.sync_alt, size: 20),
                  text: 'وحدات المطور (الربط المباشر)',
                ),
                Tab(
                  icon: Icon(Icons.inventory_2_outlined, size: 20),
                  text: 'الوحدات الداخلية (النظام المحلي)',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Tab Views
          AnimatedBuilder(
            animation: _tabController,
            builder: (context, _) {
              if (_tabController.index == 0) {
                return _buildSynchronizedDeveloperView();
              } else {
                return _buildLocalUnitsView(effectiveReadOnly: effectiveReadOnly);
              }
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SYNCHRONIZED DEVELOPER UNITS VIEW (INTEGRATION)
  // ---------------------------------------------------------------------------
  Widget _buildSynchronizedDeveloperView() {
    final mappingAsync = ref.watch(verifiedCompanyMappingProvider);
    final currencyFormatter = NumberFormat('#,###');

    return mappingAsync.when(
      data: (mapping) {
        if (mapping == null) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.link_off, size: 48, color: Colors.orange.shade400),
                  const SizedBox(height: 12),
                  const Text(
                    'خدمة الربط غير مفعلة',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'لم يتم العثور على ربط معتمد ومطابق لاسم شركتك في مشروع التكامل المشترك.\nيرجى التواصل مع مدير النظام لاعتماد الربط في قاعدة البيانات المشتركة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey, height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('إعادة فحص حالة الربط'),
                    onPressed: () => ref.invalidate(verifiedCompanyMappingProvider),
                  ),
                ],
              ),
            ),
          );
        }

        // Mapping is active and verified! Now listen to the live stream of units
        final sharedUnitsAsync = ref.watch(sharedUnitsStreamProvider);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Verified connection status banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified, color: Colors.green.shade700, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'الربط متصل ومعتمد مع المطور: ${mapping.sourceCompanyName}',
                      style: TextStyle(
                        color: Colors.green.shade800,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 18),
                    tooltip: 'تحديث',
                    onPressed: () {
                      ref.invalidate(verifiedCompanyMappingProvider);
                      ref.invalidate(sharedUnitsStreamProvider);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            sharedUnitsAsync.when(
              data: (units) {
                if (units.isEmpty) {
                  return Card(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(48),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.apartment_outlined, size: 48, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            const Text(
                              'لا توجد وحدات متزامنة من المطور العقاري حتى الآن.',
                              style: TextStyle(color: Colors.grey, fontSize: 16),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                // Group units by projectName
                final grouped = <String, List<SharedUnitModel>>{};
                for (final u in units) {
                  final pName = u.projectName.isNotEmpty ? u.projectName : 'مشروع عام';
                  grouped.putIfAbsent(pName, () => []).add(u);
                }

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: grouped.keys.length,
                  itemBuilder: (context, idx) {
                    final projectName = grouped.keys.elementAt(idx);
                    final projectUnits = grouped[projectName]!;
                    final devName = projectUnits.first.developerName;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 16),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.apartment, color: AppTheme.primaryColor),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        projectName,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (devName.isNotEmpty)
                                        Text(
                                          'المطور: $devName',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Chip(
                                  label: Text('${projectUnits.length} وحدة متزامنة'),
                                  backgroundColor: AppTheme.primaryLight.withOpacity(0.1),
                                  labelStyle: const TextStyle(
                                    color: AppTheme.primaryColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 24),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final double unitWidth;
                                if (constraints.maxWidth < 450) {
                                  unitWidth = constraints.maxWidth;
                                } else if (constraints.maxWidth < 720) {
                                  unitWidth = (constraints.maxWidth - 12) / 2;
                                } else {
                                  unitWidth = (constraints.maxWidth - 24) / 3;
                                }

                                return Wrap(
                                  spacing: 12,
                                  runSpacing: 12,
                                  children: projectUnits.map((unit) {
                                    return SizedBox(
                                      width: unitWidth,
                                      child: _buildSharedUnitCard(unit, currencyFormatter),
                                    );
                                  }).toList(),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (err, _) => Card(
                color: Colors.red.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.red),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'خطأ أثناء قراءة الوحدات المشتركة: $err',
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh, color: Colors.red),
                        onPressed: () => ref.invalidate(sharedUnitsStreamProvider),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (err, _) => Card(
        color: Colors.red.shade50,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, size: 40, color: Colors.red),
              const SizedBox(height: 10),
              Text(
                'تعذر استرجاع بيانات الربط: $err',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('إعادة المحاولة'),
                onPressed: () => ref.invalidate(verifiedCompanyMappingProvider),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSharedUnitCard(SharedUnitModel unit, NumberFormat currencyFormatter) {
    final isDeleted = unit.isDeleted;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDeleted ? Colors.red.shade50.withOpacity(0.5) : AppTheme.backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDeleted ? Colors.red.shade300 : AppTheme.borderColor,
          width: isDeleted ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Unit Code and Type
          Row(
            children: [
              Icon(
                isDeleted ? Icons.delete_sweep : Icons.meeting_room,
                size: 16,
                color: isDeleted ? Colors.red.shade700 : Colors.blueGrey,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  unit.unitNumber,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    decoration: isDeleted ? TextDecoration.lineThrough : null,
                    color: isDeleted ? Colors.red.shade900 : null,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (unit.unitType.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    unit.unitType,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),

          // Price & Area
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${currencyFormatter.format(unit.price)} ${unit.currency}',
                style: TextStyle(
                  color: isDeleted ? Colors.grey.shade700 : AppTheme.primaryColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              if (unit.area > 0)
                Text(
                  '${unit.area} م²',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade700,
                  ),
                ),
            ],
          ),

          // Textual Details
          if (unit.unitDetails.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              unit.unitDetails,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade700,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],

          const SizedBox(height: 8),

          // Exact Arabic Warning for Deleted Units or Active Status
          if (isDeleted)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.red.shade100,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.red.shade300),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.warning_amber_rounded, size: 14, color: Colors.red.shade800),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      SharedIntegrationConstants.msgUnitDeletedByDeveloper,
                      style: TextStyle(
                        color: Colors.red.shade900,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                unit.unitStatus.isNotEmpty ? unit.unitStatus : 'متاحة',
                style: TextStyle(
                  color: Colors.green.shade800,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // LOCAL INTERNAL UNITS VIEW (PRESERVED ORIGINAL FUNCTIONALITY)
  // ---------------------------------------------------------------------------
  Widget _buildLocalUnitsView({required bool effectiveReadOnly}) {
    final projectsAsync = ref.watch(projectsProvider);
    final unitsAsync = ref.watch(allUnitsProvider);
    final currencyFormatter = NumberFormat('#,###');

    final projects = projectsAsync.value ?? [];
    final units = unitsAsync.value ?? [];

    return projectsAsync.when(
      data: (_) {
        if (projects.isEmpty) {
          return Card(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(48),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.apartment, size: 48, color: Colors.grey.shade400),
                    const SizedBox(height: 12),
                    Text(
                      effectiveReadOnly
                          ? 'لا توجد مشاريع داخلية مضافة حتى الآن.'
                          : 'لا توجد مشاريع داخلية مضافة حتى الآن. يمكنك إضافة مشروع جديد للبدء.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: projects.length,
          itemBuilder: (context, index) {
            final project = projects[index];
            final projectUnits = units.where((u) => u.projectId == project.id).toList();

            return Card(
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.apartment, color: AppTheme.primaryColor),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            project.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Chip(
                          label: Text('${projectUnits.length} وحدة'),
                          backgroundColor: AppTheme.primaryLight.withOpacity(0.1),
                          labelStyle: const TextStyle(
                            color: AppTheme.primaryColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    if (projectUnits.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'لا توجد وحدات مسجلة في هذا المشروع بعد.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final double unitWidth;
                          if (constraints.maxWidth < 450) {
                            unitWidth = constraints.maxWidth;
                          } else if (constraints.maxWidth < 720) {
                            unitWidth = (constraints.maxWidth - 12) / 2;
                          } else {
                            unitWidth = (constraints.maxWidth - 24) / 3;
                          }

                          return Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: projectUnits.map((unit) {
                              return SizedBox(
                                width: unitWidth,
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppTheme.backgroundColor,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: AppTheme.borderColor),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.meeting_room, size: 16, color: Colors.blueGrey),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              unit.name,
                                              style: const TextStyle(fontWeight: FontWeight.bold),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${currencyFormatter.format(unit.price)} ${AppConstants.currency}',
                                        style: const TextStyle(
                                          color: AppTheme.primaryColor,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Text('خطأ: $err', style: const TextStyle(color: Colors.red)),
      ),
    );
  }
}
