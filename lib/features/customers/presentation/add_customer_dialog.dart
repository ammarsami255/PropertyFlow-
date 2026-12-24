import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_model.dart';
import '../../properties/data/property_repository.dart';
import '../../properties/data/shared_property_repository.dart';
import '../../properties/domain/property_models.dart';
import '../../properties/domain/shared_unit_model.dart';
import '../data/customer_repository.dart';

class AddCustomerDialog extends ConsumerStatefulWidget {
  /// If provided, this is an Admin creating/assigning a lead.
  /// If null, this is Sales adding their own customer.
  final AppUser? adminUser;

  const AddCustomerDialog({
    super.key,
    this.adminUser,
  });

  @override
  ConsumerState<AddCustomerDialog> createState() => _AddCustomerDialogState();
}

class _AddCustomerDialogState extends ConsumerState<AddCustomerDialog> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _priceController = TextEditingController();
  final _notesController = TextEditingController();

  String? _selectedDeveloper;
  String? _selectedProjectName;
  SharedUnitModel? _selectedSharedUnit;
  Project? _selectedProject;
  Unit? _selectedUnit;
  String _selectedStatus = AppConstants.statusFresh;
  String? _assignedSalesId;

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // If admin is adding a fresh lead, default status is fresh
    if (widget.adminUser != null) {
      _selectedStatus = AppConstants.statusFresh;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _priceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = ref.read(currentUserProfileProvider).value;
    if (currentUser == null) return;

    final isAdmin = widget.adminUser != null || currentUser.isAdmin;
    final salesId = isAdmin ? (_assignedSalesId ?? currentUser.uid) : currentUser.uid;

    final rawPrice = _priceController.text.replaceAll(',', '').trim();
    final price = double.tryParse(rawPrice) ?? 0.0;

    final sharedUnits = ref.read(sharedUnitsStreamProvider).value ?? [];
    final matchingSharedProject = sharedUnits
        .where((u) => !u.isDeleted && u.projectName.trim() == _selectedProjectName)
        .firstOrNull;

    final pId = _selectedSharedUnit?.sourceProjectId ?? matchingSharedProject?.sourceProjectId ?? _selectedProject?.id;
    final pName = _selectedSharedUnit?.projectName ?? _selectedProjectName ?? _selectedProject?.name;
    final uId = _selectedSharedUnit?.sourceUnitId ?? _selectedUnit?.id;
    final uName = _selectedSharedUnit != null
        ? (_selectedSharedUnit!.developerName.isNotEmpty
            ? '${_selectedSharedUnit!.developerName} - ${_selectedSharedUnit!.unitNumber} (${_selectedSharedUnit!.unitType})'
            : '${_selectedSharedUnit!.unitNumber} (${_selectedSharedUnit!.unitType})')
        : _selectedUnit?.name;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final customerRepo = ref.read(customerRepositoryProvider);
      await customerRepo.addCustomer(
        companyId: currentUser.companyId,
        salesId: salesId,
        isAdmin: isAdmin,
        name: _nameController.text,
        rawPhone: _phoneController.text,
        email: _emailController.text,
        status: _selectedStatus,
        projectId: pId,
        projectName: pName,
        unitId: uId,
        unitName: uName,
        price: price,
        notes: _notesController.text,
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت إضافة العميل بنجاح'),
          backgroundColor: AppTheme.primaryColor,
        ),
      );
    } on DuplicatePhoneException catch (e) {
      setState(() => _errorMessage = e.message);
    } on FormatException catch (e) {
      setState(() => _errorMessage = e.message);
    } on FirebaseException catch (e) {
      setState(() => _errorMessage = e.message ?? AppConstants.msgGenericError);
    } catch (e) {
      setState(() => _errorMessage = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProfileProvider).value;
    final isAdmin = widget.adminUser != null || (currentUser?.isAdmin ?? false);

    final projectsAsync = ref.watch(projectsProvider);
    final sharedUnitsAsync = ref.watch(sharedUnitsStreamProvider);
    final salesListAsync = isAdmin ? ref.watch(adminSalesListProvider) : null;

    final availableProjects = projectsAsync.value ?? [];
    final sharedUnits = sharedUnitsAsync.value ?? [];
    final activeSharedUnits = sharedUnits.where((u) => !u.isDeleted).toList();

    // 1. Available Developers (from shared integration units)
    final availableDevelopers = activeSharedUnits
        .map((u) => u.developerName.trim())
        .where((d) => d.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final effectiveDeveloper = availableDevelopers.contains(_selectedDeveloper) ? _selectedDeveloper : null;

    // 2. Available Projects (from shared units for selected developer + local projects)
    final Set<String> projectNamesSet = {};
    for (final u in activeSharedUnits) {
      if (effectiveDeveloper == null || u.developerName.trim() == effectiveDeveloper) {
        if (u.projectName.trim().isNotEmpty) {
          projectNamesSet.add(u.projectName.trim());
        }
      }
    }
    if (effectiveDeveloper == null) {
      for (final p in availableProjects) {
        if (p.name.trim().isNotEmpty) {
          projectNamesSet.add(p.name.trim());
        }
      }
    }
    final availableProjectNames = projectNamesSet.toList()..sort();
    final effectiveProjectName = availableProjectNames.contains(_selectedProjectName) ? _selectedProjectName : null;

    // 3. Filtered Units for selected project & developer
    final availableShared = activeSharedUnits.where((u) {
      if (effectiveDeveloper != null && u.developerName.trim() != effectiveDeveloper) {
        return false;
      }
      if (effectiveProjectName != null && u.projectName.trim() != effectiveProjectName) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => a.unitNumber.compareTo(b.unitNumber));

    final effectiveSharedUnit = availableShared.any((u) => u.id == _selectedSharedUnit?.id)
        ? availableShared.firstWhere((u) => u.id == _selectedSharedUnit!.id)
        : null;

    final isMobile = context.isMobile;

    final developerField = DropdownButtonFormField<String?>(
      value: effectiveDeveloper,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'المطور العقاري (اختياري)',
        prefixIcon: Icon(Icons.business_outlined, size: 20),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('الكل (جميع المطورين)', style: TextStyle(color: Colors.grey)),
        ),
        ...availableDevelopers.map((dev) => DropdownMenuItem<String?>(
              value: dev,
              child: Text(dev, overflow: TextOverflow.ellipsis),
            )),
      ],
      onChanged: (dev) {
        setState(() {
          _selectedDeveloper = dev;
          _selectedProjectName = null;
          _selectedSharedUnit = null;
          _selectedProject = null;
          _selectedUnit = null;
        });
      },
    );

    final projectField = DropdownButtonFormField<String?>(
      value: effectiveProjectName,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'المشروع (اختياري)',
        prefixIcon: Icon(Icons.apartment_outlined, size: 20),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('اختر المشروع', style: TextStyle(color: Colors.grey)),
        ),
        ...availableProjectNames.map((pName) => DropdownMenuItem<String?>(
              value: pName,
              child: Text(pName, overflow: TextOverflow.ellipsis),
            )),
      ],
      onChanged: (pName) {
        setState(() {
          _selectedProjectName = pName;
          _selectedSharedUnit = null;
          _selectedUnit = null;
          _selectedProject = availableProjects.where((p) => p.name.trim() == pName).firstOrNull;

          if (_selectedDeveloper == null && pName != null) {
            final matching = activeSharedUnits.where((u) => u.projectName.trim() == pName).toList();
            if (matching.isNotEmpty && matching.every((u) => u.developerName == matching.first.developerName)) {
              _selectedDeveloper = matching.first.developerName;
            }
          }
        });
      },
    );

    final unitField = DropdownButtonFormField<SharedUnitModel?>(
      value: effectiveSharedUnit,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'الوحدة (اختياري)',
        prefixIcon: Icon(Icons.meeting_room_outlined, size: 20),
      ),
      items: [
        const DropdownMenuItem<SharedUnitModel?>(
          value: null,
          child: Text('اختر الوحدة', style: TextStyle(color: Colors.grey)),
        ),
        ...availableShared.map((u) {
          final devTag = (_selectedDeveloper == null && u.developerName.isNotEmpty) ? '${u.developerName} | ' : '';
          final typeTag = u.unitType.isNotEmpty ? ' - ${u.unitType}' : '';
          final areaTag = u.area > 0 ? ' (${u.area.toStringAsFixed(0)} م²)' : '';
          final label = '$devTag${u.unitNumber}$typeTag$areaTag';
          return DropdownMenuItem<SharedUnitModel?>(
            value: u,
            child: Text(label, overflow: TextOverflow.ellipsis),
          );
        }),
      ],
      onChanged: (u) {
        setState(() {
          _selectedSharedUnit = u;
          if (u != null) {
            _priceController.text = u.price.toStringAsFixed(0);
            if (_selectedDeveloper == null && u.developerName.isNotEmpty) {
              _selectedDeveloper = u.developerName;
            }
            if (_selectedProjectName == null && u.projectName.isNotEmpty) {
              _selectedProjectName = u.projectName;
            }
          }
        });
      },
    );

    final priceField = TextFormField(
      controller: _priceController,
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(
        labelText: 'السعر المعروض (${AppConstants.currency}) *',
        prefixIcon: Icon(Icons.attach_money, size: 20),
      ),
      validator: (val) {
        if (val == null || val.trim().isEmpty) {
          return AppConstants.msgRequiredField;
        }
        return null;
      },
    );

    final statusField = DropdownButtonFormField<String>(
      value: _selectedStatus,
      decoration: const InputDecoration(
        labelText: 'حالة العميل',
        prefixIcon: Icon(Icons.flag_outlined, size: 20),
      ),
      items: AppConstants.allStatuses
          .map((st) => DropdownMenuItem(
                value: st,
                child: Text(AppConstants.statusLabel(st)),
              ))
          .toList(),
      onChanged: (st) {
        if (st != null) setState(() => _selectedStatus = st);
      },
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
          constraints: ResponsiveUtils.getDialogConstraints(context, maxWidth: 560),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(isMobile ? 18 : 28),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Title
                  Row(
                    children: [
                      Icon(
                        isAdmin ? Icons.person_add_alt_1 : Icons.add_circle_outline,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isAdmin ? 'إضافة عميل جديد (Fresh Lead)' : 'إضافة عميل جديد',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: isMobile ? 17 : null,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const Divider(height: 24),

                  // Error Message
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
                          Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: TextStyle(
                                color: Colors.red.shade800,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Customer Name
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'اسم العميل *',
                      prefixIcon: Icon(Icons.person_outline, size: 20),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return AppConstants.msgRequiredField;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  // Phone Number
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'رقم الهاتف (محمول مصري) *',
                      hintText: '01012345678',
                      prefixIcon: Icon(Icons.phone_outlined, size: 20),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return AppConstants.msgRequiredField;
                      }
                      if (!PhoneUtils.isValidEgyptianPhone(val)) {
                        return AppConstants.msgInvalidPhone;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  // Optional Email
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني (اختياري)',
                      prefixIcon: Icon(Icons.email_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Admin Assign to Sales Dropdown
                  if (isAdmin && salesListAsync != null && currentUser != null) ...[
                    salesListAsync.when(
                      data: (salesList) {
                        final activeSales = salesList.where((s) => s.isActive).toList();
                        final items = [
                          DropdownMenuItem<String>(
                            value: currentUser.uid,
                            child: Text(
                              currentUser.name.isNotEmpty
                                  ? '${currentUser.name} (أنا - المسؤول)'
                                  : '${currentUser.email} (أنا - المسؤول)',
                            ),
                          ),
                          ...activeSales.map((s) => DropdownMenuItem(
                                value: s.uid,
                                child: Text(s.name.isNotEmpty ? s.name : s.email),
                              )),
                        ];
                        final effectiveValue = _assignedSalesId ?? currentUser.uid;

                        return DropdownButtonFormField<String>(
                          value: effectiveValue,
                          decoration: const InputDecoration(
                            labelText: 'تعيين لمسؤول المبيعات *',
                            prefixIcon: Icon(Icons.badge_outlined, size: 20),
                          ),
                          items: items,
                          onChanged: (val) => setState(() => _assignedSalesId = val),
                        );
                      },
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Cascading Selection: Developer -> Project -> Unit
                  developerField,
                  const SizedBox(height: 14),
                  if (isMobile) ...[
                    projectField,
                    const SizedBox(height: 14),
                    unitField,
                  ] else ...[
                    Row(
                      children: [
                        Expanded(child: projectField),
                        const SizedBox(width: 12),
                        Expanded(child: unitField),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Price & Status
                  if (isMobile) ...[
                    priceField,
                    const SizedBox(height: 14),
                    statusField,
                  ] else ...[
                    Row(
                      children: [
                        Expanded(child: priceField),
                        const SizedBox(width: 12),
                        Expanded(child: statusField),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Notes
                  TextFormField(
                    controller: _notesController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات إضافية',
                      prefixIcon: Icon(Icons.note_alt_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Actions
                  if (isMobile)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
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
                                : const Text('حفظ العميل'),
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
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
                              : const Text('حفظ العميل'),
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
