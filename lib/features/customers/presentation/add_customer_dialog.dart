import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../core/widgets/whatsapp_logo_icon.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_model.dart';
import '../../properties/data/property_repository.dart';
import '../../properties/data/shared_property_repository.dart';
import '../../properties/domain/property_models.dart';
import '../../properties/domain/shared_unit_model.dart';
import '../data/customer_repository.dart';
import '../domain/customer_model.dart';

class AddCustomerDialog extends ConsumerStatefulWidget {
  /// Kept for backward compatibility; Admin privileges are strictly derived
  /// from the live authenticated user profile (`isAdmin && isActive`).
  final AppUser? adminUser;

  /// When provided, opens the dialog in edit mode for the given customer.
  final Customer? initialCustomer;

  const AddCustomerDialog({
    super.key,
    this.adminUser,
    this.initialCustomer,
  });

  @override
  ConsumerState<AddCustomerDialog> createState() => _AddCustomerDialogState();
}

class _AddCustomerDialogState extends ConsumerState<AddCustomerDialog> {
  static const String _legacyProjectKey = '__legacy_project__';
  static const String _legacyUnitKey = '__legacy_unit__';

  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _priceController = TextEditingController();
  final _notesController = TextEditingController();
  final _leadSourceNoteController = TextEditingController();
  final _lostReasonNoteController = TextEditingController();
  final _followUpNoteController = TextEditingController();
  final _manualDeveloperController = TextEditingController();
  final _manualProjectController = TextEditingController();
  final _manualUnitController = TextEditingController();

  bool _manualPropertyEntry = false;
  String? _selectedDeveloper;
  String? _selectedProjectName;
  SharedUnitModel? _selectedSharedUnit;
  String? _selectedUnitKey;
  Project? _selectedProject;
  Unit? _selectedUnit;
  String _selectedStatus = AppConstants.statusFresh;
  String? _assignedSalesId;

  // Preserved legacy project/unit values in edit mode so unrelated edits
  // never wipe deleted or local project/unit references.
  String? _preservedProjectId;
  String? _preservedProjectName;
  String? _preservedUnitId;
  String? _preservedUnitName;
  bool _keepPreservedProject = false;
  bool _keepPreservedUnit = false;

  // P1 fields
  String? _selectedLeadSource;
  String? _selectedLostReason;
  bool _addInitialFollowUp = false;
  late DateTime _followUpDate;
  late TimeOfDay _followUpTime;
  String _selectedFollowUpType = AppConstants.followUpCall;

  bool _isSubmitting = false;
  String? _errorMessage;

  bool get _isEditMode => widget.initialCustomer != null;

  String _formatPriceForInput(double price) {
    if (price == price.roundToDouble()) {
      return price.toInt().toString();
    }
    return price.toString();
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    if (now.hour < 21) {
      _followUpDate = DateTime(now.year, now.month, now.day);
      _followUpTime = TimeOfDay(hour: now.hour + 1, minute: 0);
    } else {
      final tomorrow = now.add(const Duration(days: 1));
      _followUpDate = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
      _followUpTime = const TimeOfDay(hour: 10, minute: 0);
    }

    final initial = widget.initialCustomer;
    if (initial != null) {
      _nameController.text = initial.name;
      _phoneController.text = initial.phone;
      _emailController.text = initial.email ?? '';
      _priceController.text = _formatPriceForInput(initial.price);
      _notesController.text = initial.notes ?? '';
      _selectedStatus = AppConstants.allStatuses.contains(initial.status)
          ? initial.status
          : AppConstants.statusFresh;
      _selectedLeadSource = (initial.leadSource != null &&
              AppConstants.allLeadSources.contains(initial.leadSource))
          ? initial.leadSource
          : null;
      _leadSourceNoteController.text = initial.leadSourceNote ?? '';
      _selectedLostReason = (initial.lostReason != null &&
              AppConstants.allLostReasons.contains(initial.lostReason))
          ? initial.lostReason
          : null;
      _lostReasonNoteController.text = initial.lostReasonNote ?? '';

      _preservedProjectId =
          initial.projectId?.trim().isNotEmpty == true ? initial.projectId!.trim() : null;
      _preservedProjectName =
          initial.projectName?.trim().isNotEmpty == true ? initial.projectName!.trim() : null;
      _preservedUnitId =
          initial.unitId?.trim().isNotEmpty == true ? initial.unitId!.trim() : null;
      _preservedUnitName =
          initial.unitName?.trim().isNotEmpty == true ? initial.unitName!.trim() : null;

      final isManualExisting = _preservedProjectId == null &&
          _preservedUnitId == null &&
          (_preservedProjectName != null || _preservedUnitName != null);
      if (isManualExisting) {
        _manualPropertyEntry = true;
        _manualProjectController.text = _preservedProjectName ?? '';
        _manualUnitController.text = _preservedUnitName ?? '';
      } else {
        _keepPreservedProject =
            _preservedProjectId != null || _preservedProjectName != null;
        _keepPreservedUnit =
            _preservedUnitId != null || _preservedUnitName != null;

        if (_keepPreservedProject) {
          _selectedProjectName = _preservedProjectName ?? _legacyProjectKey;
        }
        if (_keepPreservedUnit) {
          _selectedUnitKey = _legacyUnitKey;
        }
      }
      if (initial.isArchived) {
        _errorMessage = AppConstants.msgCannotEditArchived;
      }
    } else {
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
    _leadSourceNoteController.dispose();
    _lostReasonNoteController.dispose();
    _followUpNoteController.dispose();
    _manualDeveloperController.dispose();
    _manualProjectController.dispose();
    _manualUnitController.dispose();
    super.dispose();
  }

  DateTime get _combinedFollowUpDateTime => DateTime(
        _followUpDate.year,
        _followUpDate.month,
        _followUpDate.day,
        _followUpTime.hour,
        _followUpTime.minute,
      );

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

  String _formatTime(TimeOfDay time) {
    final dummy = DateTime(2000, 1, 1, time.hour, time.minute);
    return DateFormat('hh:mm a').format(dummy);
  }

  Future<void> _pickFollowUpDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final firstDate = _followUpDate.isBefore(today) ? _followUpDate : today;
    final lastDate = DateTime(now.year + 5, 12, 31);

    final picked = await showDatePicker(
      context: context,
      initialDate: _followUpDate.isAfter(lastDate) ? lastDate : _followUpDate,
      firstDate: firstDate,
      lastDate: lastDate,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _followUpDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _pickFollowUpTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _followUpTime,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _followUpTime = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = ref.read(currentUserProfileProvider).value;
    if (currentUser == null || !currentUser.isActive) {
      setState(() => _errorMessage = AppConstants.msgAccountDisabled);
      return;
    }

    final initial = widget.initialCustomer;
    if (initial != null && initial.isArchived) {
      setState(() => _errorMessage = AppConstants.msgCannotEditArchived);
      return;
    }

    // [SEC-16]: Strictly derive Admin privilege from live active profile
    final isAdmin = currentUser.isAdmin && currentUser.isActive;
    if (initial != null && !isAdmin && initial.salesId != currentUser.uid) {
      setState(() => _errorMessage = AppConstants.msgLeadReassignedAway);
      return;
    }

    String salesId = currentUser.uid;
    if (initial == null &&
        isAdmin &&
        _assignedSalesId != null &&
        _assignedSalesId != currentUser.uid) {
      final salesList = ref.read(adminSalesListProvider).value ?? const [];
      final isStillActive = salesList.any(
        (s) => s.uid == _assignedSalesId && s.isActive,
      );
      if (!isStillActive) {
        setState(() {
          _assignedSalesId = null;
          _errorMessage = AppConstants.msgInvalidTargetSales;
        });
        return;
      }
      salesId = _assignedSalesId!;
    }

    // [SEC-07] & [SEC-12]: Strict finite numeric price validation (no silent 0.0)
    final price = _parseValidPrice(_priceController.text);
    if (price == null) {
      setState(() => _errorMessage = AppConstants.msgInvalidPrice);
      return;
    }

    if (_selectedStatus == AppConstants.statusLost &&
        (_selectedLostReason == null ||
            !AppConstants.allLostReasons.contains(_selectedLostReason))) {
      setState(() => _errorMessage = AppConstants.msgLostReasonRequired);
      return;
    }

    final sharedUnits = ref.read(sharedUnitsStreamProvider).value ?? [];
    final matchingSharedProject = (_selectedProjectName != null &&
            _selectedProjectName != _legacyProjectKey)
        ? sharedUnits
            .where((u) =>
                !u.isDeleted && u.projectName.trim() == _selectedProjectName)
            .firstOrNull
        : null;

    final String? pId;
    final String? pName;
    final String? uId;
    final String? uName;

    if (_manualPropertyEntry) {
      final manualDev = _manualDeveloperController.text.trim();
      final manualProj = _manualProjectController.text.trim();
      final manualUnit = _manualUnitController.text.trim();
      final combinedUnit = (manualDev.isNotEmpty && manualUnit.isNotEmpty)
          ? '$manualDev - $manualUnit'
          : (manualUnit.isNotEmpty
              ? manualUnit
              : (manualDev.isNotEmpty ? manualDev : null));
      if (combinedUnit != null && combinedUnit.length > 200) {
        setState(() => _errorMessage = AppConstants.msgTextTooLong);
        return;
      }
      pId = null;
      pName = manualProj.isNotEmpty ? manualProj : null;
      uId = null;
      uName = combinedUnit;
    } else {
      if (_selectedProjectName == null) {
        pId = null;
        pName = null;
      } else if (_isEditMode &&
          _keepPreservedProject &&
          (_selectedProjectName == _legacyProjectKey ||
              _selectedProjectName == _preservedProjectName)) {
        pId = _preservedProjectId;
        pName = _preservedProjectName;
      } else {
        pId = _selectedSharedUnit?.sourceProjectId ??
            matchingSharedProject?.sourceProjectId ??
            _selectedProject?.id;
        pName = _selectedSharedUnit?.projectName ??
            (_selectedProjectName == _legacyProjectKey
                ? null
                : _selectedProjectName) ??
            _selectedProject?.name;
      }

      if (_selectedUnitKey == null) {
        uId = null;
        uName = null;
      } else if (_isEditMode &&
          _keepPreservedUnit &&
          _selectedUnitKey == _legacyUnitKey) {
        uId = _preservedUnitId;
        uName = _preservedUnitName;
      } else if (_selectedSharedUnit != null) {
        uId = _selectedSharedUnit!.sourceUnitId;
        uName = _selectedSharedUnit!.developerName.isNotEmpty
            ? '${_selectedSharedUnit!.developerName} - ${_selectedSharedUnit!.unitNumber} (${_selectedSharedUnit!.unitType})'
            : '${_selectedSharedUnit!.unitNumber} (${_selectedSharedUnit!.unitType})';
      } else {
        uId = _selectedUnit?.id;
        uName = _selectedUnit?.name;
      }
    }

    if (!_isEditMode && _addInitialFollowUp) {
      final now = DateTime.now();
      final maxAllowed = DateTime(now.year + 5, 12, 31, 23, 59);
      if (_combinedFollowUpDateTime.isAfter(maxAllowed)) {
        setState(() => _errorMessage = AppConstants.msgInvalidFollowUpDate);
        return;
      }
    }

    final actorName = CustomerRepository.actorNameFor(currentUser);
    final isLost = _selectedStatus == AppConstants.statusLost;
    final effectiveLeadSource = (_selectedLeadSource != null &&
            AppConstants.allLeadSources.contains(_selectedLeadSource))
        ? _selectedLeadSource
        : null;
    final effectiveFollowUpType =
        AppConstants.allFollowUpTypes.contains(_selectedFollowUpType)
            ? _selectedFollowUpType
            : AppConstants.followUpCall;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final customerRepo = ref.read(customerRepositoryProvider);

      if (initial != null) {
        final cleanEmail = _emailController.text.trim();
        final cleanNotes = _notesController.text.trim();
        final cleanSourceNote = _leadSourceNoteController.text.trim();
        final cleanLostNote = _lostReasonNoteController.text.trim();
        final rawPhone = _phoneController.text.trim();
        final nextNorm = PhoneUtils.normalizeEgyptianPhone(rawPhone);
        final phoneChanged =
            nextNorm != null && nextNorm != initial.phoneNormalized;

        final updated = initial.copyWith(
          name: _nameController.text.trim(),
          phone: rawPhone,
          phoneNormalized: nextNorm ?? initial.phoneNormalized,
          email: cleanEmail.isEmpty ? null : cleanEmail,
          clearEmail: cleanEmail.isEmpty,
          projectId: pId,
          projectName: pName,
          clearProject: pId == null && pName == null,
          unitId: uId,
          unitName: uName,
          clearUnit: uId == null && uName == null,
          price: price,
          status: _selectedStatus,
          notes: cleanNotes.isEmpty ? null : cleanNotes,
          clearNotes: cleanNotes.isEmpty,
          leadSource: effectiveLeadSource,
          leadSourceNote:
              effectiveLeadSource != null && cleanSourceNote.isNotEmpty
                  ? cleanSourceNote
                  : null,
          clearLeadSource: effectiveLeadSource == null,
          lostReason: isLost ? _selectedLostReason : null,
          lostReasonNote:
              isLost && cleanLostNote.isNotEmpty ? cleanLostNote : null,
          clearLostReason: !isLost,
        );

        await customerRepo.updateCustomerFull(
          original: initial,
          updated: updated,
          actorId: currentUser.uid,
          actorName: actorName,
        );

        if (!mounted) return;
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              phoneChanged
                  ? AppConstants.msgPhoneUpdated
                  : AppConstants.msgCustomerUpdated,
            ),
            backgroundColor: AppTheme.primaryColor,
          ),
        );
        return;
      }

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
        leadSource: effectiveLeadSource,
        leadSourceNote: effectiveLeadSource != null
            ? _leadSourceNoteController.text
            : null,
        lostReason: isLost ? _selectedLostReason : null,
        lostReasonNote: isLost ? _lostReasonNoteController.text : null,
        nextFollowUpAt: _addInitialFollowUp ? _combinedFollowUpDateTime : null,
        followUpType: _addInitialFollowUp ? effectiveFollowUpType : null,
        followUpNote:
            _addInitialFollowUp ? _followUpNoteController.text : null,
        actorId: currentUser.uid,
        actorName: actorName,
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
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } on FirebaseException catch (e) {
      if (!mounted) return;
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        setState(
          () => _errorMessage = _isEditMode
              ? AppConstants.msgLeadReassignedAway
              : 'ليست لديك صلاحية لإضافة هذا العميل',
        );
      } else {
        setState(
          () => _errorMessage = e.message ?? AppConstants.msgGenericError,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _errorMessage = e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProfileProvider).value;
    // [SEC-16]: Never trust widget.adminUser alone for authorization
    final isAdmin =
        currentUser != null && currentUser.isAdmin && currentUser.isActive;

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
    final effectiveDeveloper =
        availableDevelopers.contains(_selectedDeveloper)
            ? _selectedDeveloper
            : null;

    // 2. Available Projects (from shared units for selected developer + local projects)
    final Set<String> projectNamesSet = {};
    for (final u in activeSharedUnits) {
      if (effectiveDeveloper == null ||
          u.developerName.trim() == effectiveDeveloper) {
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

    // Preserve customer's existing project option in edit mode if missing from
    // currently active shared/local projects (e.g. deleted by developer).
    String? preservedProjectItemKey;
    String? preservedProjectDisplayLabel;
    if (_isEditMode && _keepPreservedProject && effectiveDeveloper == null) {
      if (_preservedProjectName != null) {
        if (!availableProjectNames.contains(_preservedProjectName!)) {
          availableProjectNames.insert(0, _preservedProjectName!);
          preservedProjectItemKey = _preservedProjectName!;
          preservedProjectDisplayLabel = '$_preservedProjectName (محفوظ)';
        }
      } else if (_preservedProjectId != null) {
        availableProjectNames.insert(0, _legacyProjectKey);
        preservedProjectItemKey = _legacyProjectKey;
        preservedProjectDisplayLabel = 'مشروع محفوظ ($_preservedProjectId)';
      }
    }

    final effectiveProjectName =
        availableProjectNames.contains(_selectedProjectName)
            ? _selectedProjectName
            : null;

    // 3. Filtered Units for selected project & developer
    final availableShared = activeSharedUnits.where((u) {
      if (effectiveDeveloper != null &&
          u.developerName.trim() != effectiveDeveloper) {
        return false;
      }
      if (effectiveProjectName != null &&
          u.projectName.trim() != effectiveProjectName) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => a.unitNumber.compareTo(b.unitNumber));

    // Preserve customer's previously saved unit option in edit mode when
    // missing from activeSharedUnits so editing name/phone never wipes it.
    final matchingPreservedUnit = (_isEditMode &&
            _keepPreservedUnit &&
            _preservedUnitId != null)
        ? availableShared
            .where((u) => u.sourceUnitId == _preservedUnitId)
            .firstOrNull
        : null;
    final showLegacyUnitItem = _isEditMode &&
        _keepPreservedUnit &&
        _selectedUnitKey == _legacyUnitKey &&
        matchingPreservedUnit == null;
    final legacyUnitDisplayLabel = _preservedUnitName != null
        ? '$_preservedUnitName (محفوظ)'
        : 'وحدة محفوظة (${_preservedUnitId ?? ''})';

    final String? effectiveUnitKey;
    if (_selectedUnitKey == _legacyUnitKey && _isEditMode && _keepPreservedUnit) {
      effectiveUnitKey =
          matchingPreservedUnit != null ? matchingPreservedUnit.id : _legacyUnitKey;
    } else if (_selectedUnitKey != null &&
        availableShared.any((u) => u.id == _selectedUnitKey)) {
      effectiveUnitKey = _selectedUnitKey;
    } else {
      effectiveUnitKey = null;
    }

    // Guard P1 dropdown values ([SEC-16])
    final effectiveStatus = AppConstants.allStatuses.contains(_selectedStatus)
        ? _selectedStatus
        : AppConstants.statusFresh;
    final effectiveLeadSource = (_selectedLeadSource != null &&
            AppConstants.allLeadSources.contains(_selectedLeadSource))
        ? _selectedLeadSource
        : null;
    final effectiveLostReason = (_selectedLostReason != null &&
            AppConstants.allLostReasons.contains(_selectedLostReason))
        ? _selectedLostReason
        : null;
    final effectiveFollowUpType =
        AppConstants.allFollowUpTypes.contains(_selectedFollowUpType)
            ? _selectedFollowUpType
            : AppConstants.followUpCall;

    final isMobile = context.isMobile;
    final isLost = effectiveStatus == AppConstants.statusLost;

    final developerField = DropdownButtonFormField<String?>(
      key: ValueKey('dev_$effectiveDeveloper'),
      initialValue: effectiveDeveloper,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'المطور العقاري (اختياري)',
        prefixIcon: Icon(Icons.business_outlined, size: 20),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text(
            'الكل (جميع المطورين)',
            style: TextStyle(color: Colors.grey),
          ),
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
          _selectedUnitKey = null;
          _selectedProject = null;
          _selectedUnit = null;
          _keepPreservedProject = false;
          _keepPreservedUnit = false;
        });
      },
    );

    final projectField = DropdownButtonFormField<String?>(
      key: ValueKey('proj_${effectiveDeveloper}_$effectiveProjectName'),
      initialValue: effectiveProjectName,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'المشروع (اختياري)',
        prefixIcon: Icon(Icons.apartment_outlined, size: 20),
      ),
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: Text(
            _isEditMode ? 'بدون مشروع' : 'اختر المشروع',
            style: const TextStyle(color: Colors.grey),
          ),
        ),
        ...availableProjectNames.map((pName) => DropdownMenuItem<String?>(
              value: pName,
              child: Text(
                pName == preservedProjectItemKey &&
                        preservedProjectDisplayLabel != null
                    ? preservedProjectDisplayLabel
                    : pName,
                overflow: TextOverflow.ellipsis,
              ),
            )),
      ],
      onChanged: (pName) {
        setState(() {
          final changedProject = pName != _selectedProjectName;
          _selectedProjectName = pName;
          if (changedProject) {
            _selectedSharedUnit = null;
            _selectedUnitKey = null;
            _selectedUnit = null;
            _keepPreservedUnit = false;
          }
          if (pName == null) {
            _keepPreservedProject = false;
            _keepPreservedUnit = false;
            _selectedProject = null;
          } else {
            _keepPreservedProject = _isEditMode &&
                (pName == _legacyProjectKey ||
                    (_preservedProjectName != null &&
                        pName == _preservedProjectName));
            _selectedProject = availableProjects
                .where((p) => p.name.trim() == pName)
                .firstOrNull;
          }

          if (_selectedDeveloper == null &&
              pName != null &&
              pName != _legacyProjectKey) {
            final matching = activeSharedUnits
                .where((u) => u.projectName.trim() == pName)
                .toList();
            if (matching.isNotEmpty &&
                matching.every(
                  (u) => u.developerName == matching.first.developerName,
                )) {
              _selectedDeveloper = matching.first.developerName;
            }
          }
        });
      },
    );

    final unitField = DropdownButtonFormField<String?>(
      key: ValueKey(
        'unit_${effectiveDeveloper}_${effectiveProjectName}_$effectiveUnitKey',
      ),
      initialValue: effectiveUnitKey,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'الوحدة (اختياري)',
        prefixIcon: Icon(Icons.meeting_room_outlined, size: 20),
      ),
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: Text(
            _isEditMode ? 'بدون وحدة' : 'اختر الوحدة',
            style: const TextStyle(color: Colors.grey),
          ),
        ),
        if (showLegacyUnitItem)
          DropdownMenuItem<String?>(
            value: _legacyUnitKey,
            child: Text(
              legacyUnitDisplayLabel,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ...availableShared.map((u) {
          final devTag = (_selectedDeveloper == null && u.developerName.isNotEmpty)
              ? '${u.developerName} | '
              : '';
          final typeTag = u.unitType.isNotEmpty ? ' - ${u.unitType}' : '';
          final areaTag =
              u.area > 0 ? ' (${u.area.toStringAsFixed(0)} م²)' : '';
          final label = '$devTag${u.unitNumber}$typeTag$areaTag';
          return DropdownMenuItem<String?>(
            value: u.id,
            child: Text(label, overflow: TextOverflow.ellipsis),
          );
        }),
      ],
      onChanged: (unitKey) {
        setState(() {
          _selectedUnitKey = unitKey;
          if (unitKey == null) {
            _selectedSharedUnit = null;
            _selectedUnit = null;
            _keepPreservedUnit = false;
          } else if (unitKey == _legacyUnitKey) {
            _selectedSharedUnit = null;
            _keepPreservedUnit = true;
          } else {
            final u =
                availableShared.where((item) => item.id == unitKey).firstOrNull;
            _selectedSharedUnit = u;
            _keepPreservedUnit = false;
            if (u != null) {
              _priceController.text = u.price.toStringAsFixed(0);
              if (_selectedDeveloper == null && u.developerName.isNotEmpty) {
                _selectedDeveloper = u.developerName;
              }
              if (_selectedProjectName == null && u.projectName.isNotEmpty) {
                _selectedProjectName = u.projectName;
                _keepPreservedProject = false;
              }
            }
          }
        });
      },
    );

    final priceField = TextFormField(
      controller: _priceController,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(
        labelText: 'السعر المعروض (${AppConstants.currency}) *',
        prefixIcon: Icon(Icons.attach_money, size: 20),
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
    );

    final statusField = DropdownButtonFormField<String>(
      key: ValueKey('status_$effectiveStatus'),
      initialValue: effectiveStatus,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'حالة العميل',
        prefixIcon: Icon(Icons.flag_outlined, size: 20),
      ),
      items: AppConstants.allStatuses
          .map((st) => DropdownMenuItem(
                value: st,
                child: Text(
                  AppConstants.statusLabel(st),
                  overflow: TextOverflow.ellipsis,
                ),
              ))
          .toList(),
      onChanged: (st) {
        if (st != null) {
          setState(() {
            _selectedStatus = st;
            if (st != AppConstants.statusLost) {
              _selectedLostReason = null;
              _lostReasonNoteController.clear();
            }
          });
        }
      },
    );

    final leadSourceField = DropdownButtonFormField<String?>(
      key: ValueKey('source_$effectiveLeadSource'),
      initialValue: effectiveLeadSource,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'مصدر العميل (اختياري)',
        prefixIcon: Icon(Icons.campaign_outlined, size: 20),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('غير محدد', style: TextStyle(color: Colors.grey)),
        ),
        ...AppConstants.allLeadSources.map((src) => DropdownMenuItem<String?>(
              value: src,
              child: Row(
                children: [
                  if (src == AppConstants.leadSourceWhatsapp)
                    const WhatsappLogoIcon(size: 17)
                  else
                    Icon(
                      AppConstants.leadSourceIcon(src),
                      size: 17,
                      color: AppConstants.leadSourceColor(src),
                    ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      AppConstants.leadSourceLabel(src),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            )),
      ],
      onChanged: (src) {
        setState(() {
          _selectedLeadSource = src;
          if (src == null) {
            _leadSourceNoteController.clear();
          }
        });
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
          constraints:
              ResponsiveUtils.getDialogConstraints(context, maxWidth: 580),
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
                        _isEditMode
                            ? Icons.edit_outlined
                            : (isAdmin
                                ? Icons.person_add_alt_1
                                : Icons.add_circle_outline),
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _isEditMode
                              ? 'تعديل بيانات العميل'
                              : (isAdmin
                                  ? 'إضافة عميل جديد (Fresh Lead)'
                                  : 'إضافة عميل جديد'),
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
                            : () => Navigator.of(context).pop(),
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
                    maxLength: AppConstants.maxNameLength,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(
                        AppConstants.maxNameLength,
                      ),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'اسم العميل *',
                      prefixIcon: Icon(Icons.person_outline, size: 20),
                      counterText: '',
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return AppConstants.msgRequiredField;
                      }
                      if (val.trim().length > AppConstants.maxNameLength) {
                        return AppConstants.msgTextTooLong;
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
                    maxLength: AppConstants.maxEmailLength,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(
                        AppConstants.maxEmailLength,
                      ),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني (اختياري)',
                      prefixIcon: Icon(Icons.email_outlined, size: 20),
                      counterText: '',
                    ),
                    validator: (val) {
                      if (val != null &&
                          val.trim().length > AppConstants.maxEmailLength) {
                        return AppConstants.msgTextTooLong;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  // Admin Assign to Sales Dropdown (create mode only; reassign uses ReassignLeadDialog)
                  if (!_isEditMode && isAdmin && salesListAsync != null) ...[
                    salesListAsync.when(
                      data: (salesList) {
                        final activeSales = salesList
                            .where((s) => s.isActive && s.uid != currentUser.uid)
                            .toList();
                        final validUids = <String>[
                          currentUser.uid,
                          ...activeSales.map((s) => s.uid),
                        ];
                        final items = [
                          DropdownMenuItem<String>(
                            value: currentUser.uid,
                            child: Text(
                              currentUser.name.isNotEmpty
                                  ? '${currentUser.name} (أنا - المسؤول)'
                                  : '${currentUser.email} (أنا - المسؤول)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...activeSales.map((s) => DropdownMenuItem(
                                value: s.uid,
                                child: Text(
                                  s.name.isNotEmpty ? s.name : s.email,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              )),
                        ];
                        // [SEC-16]: Guard membership against live active reps
                        final effectiveValue = (_assignedSalesId != null &&
                                validUids.contains(_assignedSalesId))
                            ? _assignedSalesId!
                            : currentUser.uid;

                        return DropdownButtonFormField<String>(
                          key: ValueKey(
                            'assign_${effectiveValue}_${validUids.join('|')}',
                          ),
                          initialValue: effectiveValue,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'تعيين لمسؤول المبيعات *',
                            prefixIcon: Icon(Icons.badge_outlined, size: 20),
                          ),
                          items: items,
                          onChanged: (val) =>
                              setState(() => _assignedSalesId = val),
                        );
                      },
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Property Selection Mode Toggle: Database vs Manual Entry
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.storage_outlined, size: 16),
                        label: const Text('من قاعدة البيانات'),
                        selected: !_manualPropertyEntry,
                        onSelected: _isSubmitting
                            ? null
                            : (selected) {
                                if (selected) {
                                  setState(() => _manualPropertyEntry = false);
                                }
                              },
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('إدخال يدوي'),
                        selected: _manualPropertyEntry,
                        onSelected: _isSubmitting
                            ? null
                            : (selected) {
                                if (selected) {
                                  setState(() {
                                    _manualPropertyEntry = true;
                                    if (_manualDeveloperController.text
                                            .trim()
                                            .isEmpty &&
                                        effectiveDeveloper != null) {
                                      _manualDeveloperController.text =
                                          effectiveDeveloper;
                                    }
                                    if (_manualProjectController.text
                                            .trim()
                                            .isEmpty &&
                                        _selectedProjectName != null &&
                                        _selectedProjectName !=
                                            _legacyProjectKey) {
                                      _manualProjectController.text =
                                          _selectedProjectName!;
                                    }
                                    if (_manualUnitController.text
                                            .trim()
                                            .isEmpty &&
                                        _selectedSharedUnit != null) {
                                      _manualUnitController.text =
                                          _selectedSharedUnit!.unitType
                                                  .isNotEmpty
                                              ? '${_selectedSharedUnit!.unitNumber} (${_selectedSharedUnit!.unitType})'
                                              : _selectedSharedUnit!.unitNumber;
                                    }
                                  });
                                }
                              },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (_manualPropertyEntry) ...[
                    TextFormField(
                      controller: _manualDeveloperController,
                      enabled: !_isSubmitting,
                      maxLength: 100,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(100),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'المطور العقاري (يدوي - اختياري)',
                        hintText: 'مثال: إعمار مصر أو بالم هيلز',
                        prefixIcon: Icon(Icons.business_outlined, size: 20),
                        counterText: '',
                      ),
                      validator: (val) {
                        final dev = (val ?? '').trim();
                        final unit = _manualUnitController.text.trim();
                        final combinedLen =
                            (dev.isNotEmpty && unit.isNotEmpty)
                                ? dev.length + 3 + unit.length
                                : dev.length;
                        if (combinedLen > 200) {
                          return AppConstants.msgTextTooLong;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    if (isMobile) ...[
                      TextFormField(
                        controller: _manualProjectController,
                        enabled: !_isSubmitting,
                        maxLength: 200,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(200),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'المشروع (يدوي - اختياري)',
                          hintText: 'اكتب اسم المشروع',
                          prefixIcon: Icon(Icons.apartment_outlined, size: 20),
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _manualUnitController,
                        enabled: !_isSubmitting,
                        maxLength: 200,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(200),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'الوحدة (يدوي - اختياري)',
                          hintText: 'مثال: شقة 102 - 150 م²',
                          prefixIcon: Icon(
                            Icons.meeting_room_outlined,
                            size: 20,
                          ),
                          counterText: '',
                        ),
                        validator: (val) {
                          final unit = (val ?? '').trim();
                          final dev = _manualDeveloperController.text.trim();
                          final combinedLen =
                              (dev.isNotEmpty && unit.isNotEmpty)
                                  ? dev.length + 3 + unit.length
                                  : unit.length;
                          if (combinedLen > 200) {
                            return AppConstants.msgTextTooLong;
                          }
                          return null;
                        },
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _manualProjectController,
                              enabled: !_isSubmitting,
                              maxLength: 200,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(200),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'المشروع (يدوي - اختياري)',
                                hintText: 'اكتب اسم المشروع',
                                prefixIcon: Icon(
                                  Icons.apartment_outlined,
                                  size: 20,
                                ),
                                counterText: '',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _manualUnitController,
                              enabled: !_isSubmitting,
                              maxLength: 200,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(200),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'الوحدة (يدوي - اختياري)',
                                hintText: 'مثال: شقة 102 - 150 م²',
                                prefixIcon: Icon(
                                  Icons.meeting_room_outlined,
                                  size: 20,
                                ),
                                counterText: '',
                              ),
                              validator: (val) {
                                final unit = (val ?? '').trim();
                                final dev =
                                    _manualDeveloperController.text.trim();
                                final combinedLen =
                                    (dev.isNotEmpty && unit.isNotEmpty)
                                        ? dev.length + 3 + unit.length
                                        : unit.length;
                                if (combinedLen > 200) {
                                  return AppConstants.msgTextTooLong;
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ] else ...[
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

                  // Mandatory Lost Reason section when status == 'lost'
                  if (isLost) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<String?>(
                            key: ValueKey('lost_reason_$effectiveLostReason'),
                            initialValue: effectiveLostReason,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'سبب الخسارة *',
                              prefixIcon: Icon(
                                Icons.heart_broken_outlined,
                                size: 20,
                              ),
                            ),
                            hint: const Text('اختر سبب الخسارة'),
                            items: AppConstants.allLostReasons
                                .map((reason) => DropdownMenuItem<String?>(
                                      value: reason,
                                      child: Row(
                                        children: [
                                          Icon(
                                            AppConstants.lostReasonIcon(reason),
                                            size: 17,
                                            color: AppConstants.lostReasonColor(
                                              reason,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              AppConstants.lostReasonLabel(
                                                reason,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ))
                                .toList(),
                            onChanged: (val) =>
                                setState(() => _selectedLostReason = val),
                            validator: (val) {
                              if (_selectedStatus == AppConstants.statusLost &&
                                  (val == null ||
                                      !AppConstants.allLostReasons
                                          .contains(val))) {
                                return AppConstants.msgLostReasonRequired;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _lostReasonNoteController,
                            maxLines: 2,
                            maxLength: AppConstants.maxShortNoteLength,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(
                                AppConstants.maxShortNoteLength,
                              ),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'تفاصيل إضافية لسبب الخسارة (اختياري)',
                              prefixIcon: Icon(
                                Icons.notes_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Lead Source (optional) + optional note
                  leadSourceField,
                  if (effectiveLeadSource != null) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _leadSourceNoteController,
                      maxLength: AppConstants.maxShortNoteLength,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(
                          AppConstants.maxShortNoteLength,
                        ),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'تفاصيل مصدر العميل (اختياري)',
                        hintText: 'مثال: حملة رمضان أو اسم الشخص المُحيل',
                        prefixIcon: Icon(Icons.info_outline, size: 20),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Optional Initial Follow-up toggle & section (create mode only; FollowUpDialog handles edits)
                  if (!_isEditMode) ...[
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.backgroundColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SwitchListTile(
                          value: _addInitialFollowUp,
                          onChanged: _isSubmitting
                              ? null
                              : (val) =>
                                  setState(() => _addInitialFollowUp = val),
                          activeThumbColor: AppTheme.primaryColor,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          secondary: const Icon(
                            Icons.event_outlined,
                            color: AppTheme.primaryColor,
                          ),
                          title: const Text(
                            'جدولة متابعة أولى (اختياري)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        if (_addInitialFollowUp) ...[
                          const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                DropdownButtonFormField<String>(
                                  key: ValueKey(
                                    'fu_type_$effectiveFollowUpType',
                                  ),
                                  initialValue: effectiveFollowUpType,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'نوع المتابعة',
                                    prefixIcon: Icon(
                                      Icons.category_outlined,
                                      size: 20,
                                    ),
                                  ),
                                  items: AppConstants.allFollowUpTypes
                                      .map((type) => DropdownMenuItem<String>(
                                            value: type,
                                            child: Row(
                                              children: [
                                                Icon(
                                                  AppConstants.followUpTypeIcon(
                                                    type,
                                                  ),
                                                  size: 17,
                                                  color: AppConstants
                                                      .followUpTypeColor(type),
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    AppConstants
                                                        .followUpTypeLabel(
                                                      type,
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(
                                        () => _selectedFollowUpType = val,
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(height: 12),
                                if (isMobile) ...[
                                  _buildFollowUpDateField(),
                                  const SizedBox(height: 12),
                                  _buildFollowUpTimeField(),
                                ] else ...[
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildFollowUpDateField(),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _buildFollowUpTimeField(),
                                      ),
                                    ],
                                  ),
                                ],
                                if (_combinedFollowUpDateTime
                                    .isBefore(DateTime.now())) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'تنبيه: الموعد المختار في الماضي، ستظهر المتابعة كمتأخرة.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.amber.shade900,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _followUpNoteController,
                                  maxLength: AppConstants.maxShortNoteLength,
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                      AppConstants.maxShortNoteLength,
                                    ),
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'ملاحظة المتابعة (اختياري)',
                                    prefixIcon: Icon(
                                      Icons.note_alt_outlined,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ],

                  // Notes
                  TextFormField(
                    controller: _notesController,
                    maxLines: 3,
                    maxLength: AppConstants.maxCustomerNotesLength,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(
                        AppConstants.maxCustomerNotesLength,
                      ),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات إضافية',
                      prefixIcon: Icon(Icons.note_alt_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Actions
                  if (isMobile)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isSubmitting
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: const Text('إلغاء'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: (_isSubmitting ||
                                    (_isEditMode &&
                                        widget.initialCustomer!.isArchived))
                                ? null
                                : _submit,
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _isEditMode ? 'حفظ التعديلات' : 'حفظ العميل',
                                  ),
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
                              : () => Navigator.of(context).pop(),
                          child: const Text('إلغاء'),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: (_isSubmitting ||
                                  (_isEditMode &&
                                      widget.initialCustomer!.isArchived))
                              ? null
                              : _submit,
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _isEditMode ? 'حفظ التعديلات' : 'حفظ العميل',
                                ),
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

  Widget _buildFollowUpDateField() {
    return InkWell(
      onTap: _isSubmitting ? null : _pickFollowUpDate,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'التاريخ',
          prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(
          DateFormat('yyyy/MM/dd').format(_followUpDate),
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _buildFollowUpTimeField() {
    return InkWell(
      onTap: _isSubmitting ? null : _pickFollowUpTime,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'الوقت',
          prefixIcon: Icon(Icons.access_time, size: 18),
        ),
        child: Text(
          _formatTime(_followUpTime),
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
      ),
    );
  }
}
