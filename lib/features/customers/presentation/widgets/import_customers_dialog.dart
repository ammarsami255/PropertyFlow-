import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/domain/user_model.dart';
import '../../../properties/data/property_repository.dart';
import '../../../properties/data/shared_property_repository.dart';
import '../../data/customer_import_export_service.dart';
import '../../data/customer_repository.dart';
import '../../data/file_export_helper.dart';
import 'export_customers_dialog.dart' show ExportFileSaver;

class PickedImportFile {
  final String name;
  final Uint8List bytes;

  const PickedImportFile({
    required this.name,
    required this.bytes,
  });
}

typedef ImportFilePicker = Future<PickedImportFile?> Function();

class ImportCustomersDialog extends ConsumerStatefulWidget {
  final ExportFileSaver? onSaveFile;
  final ImportFilePicker? onPickFile;

  const ImportCustomersDialog({
    super.key,
    this.onSaveFile,
    this.onPickFile,
  });

  @override
  ConsumerState<ImportCustomersDialog> createState() =>
      _ImportCustomersDialogState();
}

class _ImportCustomersDialogState extends ConsumerState<ImportCustomersDialog> {
  int _step = 0; // 0: pick, 1: map & preview, 2: importing, 3: summary
  bool _isBusy = false;
  String? _errorMessage;

  String? _fileName;
  ParsedImportTable? _table;
  Map<ImportField, int?> _columnMapping = {
    for (final f in ImportField.values) f: null,
  };
  String? _defaultSalesId;

  int _doneCount = 0;
  int _totalCount = 0;
  ImportSummary? _summary;

  Future<void> _downloadTemplate({required bool asCsv}) async {
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final bytes = asCsv
          ? CustomerImportExportService.buildTemplateCsv()
          : CustomerImportExportService.buildTemplateExcel();
      final saver = widget.onSaveFile ?? saveExportedFile;
      final completed = await saver(
        bytes: bytes,
        fileName: asCsv ? 'customers_template.csv' : 'customers_template.xlsx',
        mimeType: asCsv
            ? CustomerImportExportService.csvMimeType
            : CustomerImportExportService.xlsxMimeType,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            completed
                ? 'تم تجهيز قالب ${asCsv ? 'CSV' : 'Excel'} بنجاح'
                : 'تم إلغاء تحميل القالب',
          ),
          backgroundColor: completed ? Colors.green.shade700 : null,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر إنشاء قالب الاستيراد';
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _downloadErrorReport({
    required bool asCsv,
    ImportSummary? targetSummary,
  }) async {
    final summary = targetSummary ?? _summary;
    if (summary == null || !summary.hasErrors) return;

    setState(() => _isBusy = true);
    try {
      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final bytes = asCsv
          ? CustomerImportExportService.buildErrorReportCsv(summary)
          : CustomerImportExportService.buildErrorReportExcel(summary);
      final saver = widget.onSaveFile ?? saveExportedFile;
      final completed = await saver(
        bytes: bytes,
        fileName: 'import_errors_$stamp.${asCsv ? 'csv' : 'xlsx'}',
        mimeType: asCsv
            ? CustomerImportExportService.csvMimeType
            : CustomerImportExportService.xlsxMimeType,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            completed
                ? 'تم تصدير تقرير الأخطاء بنجاح'
                : 'تم إلغاء تحميل تقرير الأخطاء',
          ),
          backgroundColor: completed ? Colors.green.shade700 : null,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر تصدير تقرير الأخطاء'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _pickFile() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    try {
      PickedImportFile? picked;
      if (widget.onPickFile != null) {
        picked = await widget.onPickFile!();
      } else {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['csv', 'xlsx'],
        );
        if (file != null) {
          final bytes = await file.readAsBytes();
          picked = PickedImportFile(name: file.name, bytes: bytes);
        }
      }

      if (picked == null) {
        if (mounted) setState(() => _isBusy = false);
        return;
      }

      final parsed = CustomerImportExportService.parseFileBytes(
        bytes: picked.bytes,
        fileName: picked.name,
      );

      if (parsed.isEmpty) {
        throw const FormatException('الملف فارغ أو لا يحتوي على صف عناوين.');
      }
      if (parsed.rows.isEmpty) {
        throw const FormatException(
          'الملف يحتوي على العناوين فقط ولا توجد صفوف بيانات للاستيراد.',
        );
      }

      final mapped = CustomerImportExportService.autoMapColumns(parsed.headers);
      if (!mounted) return;
      setState(() {
        _fileName = picked!.name;
        _table = parsed;
        _columnMapping = mapped;
        _step = 1;
        _isBusy = false;
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorMessage = 'تعذر قراءة الملف المختار. يرجى التأكد من سلامته.';
      });
    }
  }

  List<AppUser> _activeAssignees(AppUser? admin, List<AppUser> salesList) {
    final result = <AppUser>[];
    if (admin != null && admin.isActive) {
      result.add(admin);
    }
    for (final s in salesList) {
      if (s.isActive && s.uid != admin?.uid) {
        result.add(s);
      }
    }
    return result;
  }

  String _assigneeLabel(AppUser user) {
    final name = user.name.trim();
    final email = user.email.trim();
    final base = name.isNotEmpty
        ? name
        : (email.isNotEmpty ? email : AppConstants.msgUnknownEmployee);
    return user.isAdmin ? '$base (مسؤول)' : base;
  }

  bool get _hasRequiredColumnsMapped => ImportField.values
      .where((f) => f.isRequired)
      .every((f) => _columnMapping[f] != null);

  Future<void> _startImport({
    required AppUser actor,
    required ImportValidationResult validation,
  }) async {
    if (!actor.isAdmin || !actor.isActive) {
      setState(() => _errorMessage = AppConstants.msgArchivePermissionDenied);
      return;
    }

    setState(() {
      _step = 2;
      _doneCount = 0;
      _totalCount = validation.validRows.length;
      _errorMessage = null;
    });

    try {
      final summary = await CustomerImportExportService.executeImport(
        actor: actor,
        validation: validation,
        repository: ref.read(customerRepositoryProvider),
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() {
            _doneCount = done;
            _totalCount = total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _step = 3;
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _step = 1;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _step = 1;
        _errorMessage = AppConstants.msgGenericError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(currentUserProfileProvider).valueOrNull;
    final salesList = ref.watch(adminSalesListProvider).valueOrNull ?? const [];
    final localProjects = ref.watch(projectsProvider).valueOrNull ?? const [];
    final localUnits = ref.watch(allUnitsProvider).valueOrNull ?? const [];
    final sharedUnits =
        ref.watch(sharedUnitsStreamProvider).valueOrNull ?? const [];

    final screenWidth = MediaQuery.sizeOf(context).width;
    final dialogWidth = screenWidth < 680 ? screenWidth - 32 : 640.0;

    if (admin == null || !admin.isAdmin || !admin.isActive) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('غير مصرح'),
          content: const Text(AppConstants.msgArchivePermissionDenied),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      );
    }

    final assignees = _activeAssignees(admin, salesList);
    final assigneeIds = {for (final a in assignees) a.uid};
    final effectiveDefaultSalesId =
        (_defaultSalesId != null && assigneeIds.contains(_defaultSalesId))
            ? _defaultSalesId!
            : (assignees.isNotEmpty ? assignees.first.uid : '');

    ImportValidationResult? validation;
    if (_step == 1 && _table != null && _hasRequiredColumnsMapped) {
      validation = CustomerImportExportService.validateRows(
        table: _table!,
        columnMapping: _columnMapping,
        companyId: admin.companyId,
        defaultSalesId: effectiveDefaultSalesId,
        availableAssignees: assignees,
        localProjects: localProjects,
        localUnits: localUnits,
        sharedUnits: sharedUnits,
      );
    }

    return PopScope(
      canPop: _step != 2,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              const Icon(Icons.upload_file, color: AppTheme.primaryColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _stepTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              if (_step != 2)
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.of(context).pop(),
                ),
            ],
          ),
          content: SizedBox(
            width: dialogWidth,
            child: SingleChildScrollView(
              child: _buildStepBody(
                admin: admin,
                assignees: assignees,
                effectiveDefaultSalesId: effectiveDefaultSalesId,
                validation: validation,
              ),
            ),
          ),
          actions: _buildActions(
            admin: admin,
            effectiveDefaultSalesId: effectiveDefaultSalesId,
            validation: validation,
          ),
        ),
      ),
    );
  }

  String _stepTitle() {
    switch (_step) {
      case 0:
        return 'استيراد العملاء (CSV / Excel)';
      case 1:
        return 'مطابقة الأعمدة ومعاينة البيانات';
      case 2:
        return 'جارٍ استيراد العملاء';
      case 3:
        return 'ملخص عملية الاستيراد';
      default:
        return 'استيراد العملاء';
    }
  }

  Widget _buildStepBody({
    required AppUser admin,
    required List<AppUser> assignees,
    required String effectiveDefaultSalesId,
    required ImportValidationResult? validation,
  }) {
    switch (_step) {
      case 0:
        return _buildPickStep();
      case 1:
        return _buildMappingStep(
          assignees: assignees,
          effectiveDefaultSalesId: effectiveDefaultSalesId,
          validation: validation,
        );
      case 2:
        return _buildProgressStep();
      case 3:
        return _buildSummaryStep();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildPickStep() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: AppTheme.primaryColor.withValues(alpha: 0.25),
            ),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'إرشادات الاستيراد:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                ),
              ),
              SizedBox(height: 6),
              Text(
                '• الأعمدة المطلوبة: الاسم، رقم الهاتف، السعر.',
                style: TextStyle(fontSize: 13),
              ),
              Text(
                '• يدعم ملفات Excel (.xlsx) وملفات CSV بترميز UTF-8.',
                style: TextStyle(fontSize: 13),
              ),
              Text(
                '• يتم فحص التكرار وصلاحية الأرقام المصرية والمشاريع/الوحدات تلقائياً.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          '1. تحميل قالب جاهز (اختياري)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.table_chart_outlined, size: 18),
              label: const Text('قالب Excel'),
              onPressed: _isBusy ? null : () => _downloadTemplate(asCsv: false),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.description_outlined, size: 18),
              label: const Text('قالب CSV'),
              onPressed: _isBusy ? null : () => _downloadTemplate(asCsv: true),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          '2. اختيار ملف العملاء',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: Column(
            children: [
              Icon(
                Icons.cloud_upload_outlined,
                size: 40,
                color: AppTheme.primaryColor.withValues(alpha: 0.75),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                icon: _isBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.folder_open_outlined, size: 18),
                label: const Text('اختيار ملف CSV أو Excel'),
                onPressed: _isBusy ? null : _pickFile,
              ),
            ],
          ),
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Text(
              _errorMessage!,
              style: TextStyle(color: Colors.red.shade800, fontSize: 13),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMappingStep({
    required List<AppUser> assignees,
    required String effectiveDefaultSalesId,
    required ImportValidationResult? validation,
  }) {
    final table = _table!;
    final headers = table.headers;
    final previewErrors = validation == null
        ? const <ImportErrorRow>[]
        : [
            ...validation.duplicateRows,
            ...validation.invalidRows,
          ].take(5).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // File header info
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.insert_drive_file_outlined,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(
                    '${_fileName ?? ''} (${table.rows.length} صف)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            TextButton.icon(
              icon: const Icon(Icons.swap_horiz, size: 16),
              label: const Text('تغيير الملف'),
              onPressed: _isBusy ? null : () => setState(() => _step = 0),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Default Assignee Dropdown
        DropdownButtonFormField<String>(
          value: effectiveDefaultSalesId.isNotEmpty
              ? effectiveDefaultSalesId
              : null,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'مسؤول المبيعات الافتراضي (عند ترك العمود فارغاً)',
            prefixIcon: Icon(Icons.badge_outlined, size: 20),
          ),
          items: assignees
              .map(
                (u) => DropdownMenuItem(
                  value: u.uid,
                  child: Text(
                    _assigneeLabel(u),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _defaultSalesId = val);
          },
        ),
        const SizedBox(height: 14),

        // Validation preview chips
        if (!_hasRequiredColumnsMapped)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Text(
              'يرجى ربط الأعمدة المطلوبة: الاسم، رقم الهاتف، السعر.',
              style: TextStyle(color: Colors.orange.shade900, fontSize: 13),
            ),
          )
        else if (validation != null) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildMetricChip(
                label: 'صالح للاستيراد',
                count: validation.validRows.length,
                color: Colors.green.shade700,
              ),
              _buildMetricChip(
                label: 'مكرر بالملف',
                count: validation.duplicateRows.length,
                color: Colors.orange.shade800,
              ),
              _buildMetricChip(
                label: 'غير صالح',
                count: validation.invalidRows.length,
                color: Colors.red.shade700,
              ),
            ],
          ),
          if (previewErrors.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'أمثلة على الصفوف المستبعدة:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: Colors.red.shade800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ...previewErrors.map(
                    (e) => Text(
                      '• صف ${e.rowNumber}: ${e.reason}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.red.shade900,
                      ),
                    ),
                  ),
                  if (validation.validRows.isEmpty &&
                      (validation.duplicateRows.isNotEmpty ||
                          validation.invalidRows.isNotEmpty)) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          icon: const Icon(
                            Icons.table_chart_outlined,
                            size: 16,
                          ),
                          label: const Text('تحميل تقرير الأخطاء Excel'),
                          onPressed: _isBusy
                              ? null
                              : () => _downloadErrorReport(
                                    asCsv: false,
                                    targetSummary: ImportSummary(
                                      importedCount: 0,
                                      duplicateRows: validation.duplicateRows,
                                      invalidRows: validation.invalidRows,
                                      failedRows: const [],
                                    ),
                                  ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(
                            Icons.description_outlined,
                            size: 16,
                          ),
                          label: const Text('تحميل تقرير الأخطاء CSV'),
                          onPressed: _isBusy
                              ? null
                              : () => _downloadErrorReport(
                                    asCsv: true,
                                    targetSummary: ImportSummary(
                                      importedCount: 0,
                                      duplicateRows: validation.duplicateRows,
                                      invalidRows: validation.invalidRows,
                                      failedRows: const [],
                                    ),
                                  ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
        const SizedBox(height: 14),

        const Text(
          'مطابقة الأعمدة',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        Builder(
          builder: (context) {
            final columnToFields = <int, List<ImportField>>{};
            for (final entry in _columnMapping.entries) {
              final col = entry.value;
              if (col != null && col >= 0 && col < headers.length) {
                columnToFields.putIfAbsent(col, () => []).add(entry.key);
              }
            }
            final duplicateWarnings = columnToFields.entries
                .where((e) => e.value.length > 1)
                .map((e) {
                  final colLabel = headers[e.key].isNotEmpty
                      ? headers[e.key]
                      : 'عمود ${e.key + 1}';
                  final fieldNames = e.value.map((f) => f.label).join('، ');
                  return 'العمود "$colLabel" مرتبط بأكثر من حقل: $fieldNames';
                })
                .toList();
            if (duplicateWarnings.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: Colors.amber.shade900,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'تنبيه: يوجد أعمدة مكررة في المطابقة',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: Colors.amber.shade900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ...duplicateWarnings.map(
                      (w) => Text(
                        '• $w',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.amber.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),

        // Column Mapping List
        Container(
          constraints: const BoxConstraints(maxHeight: 260),
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.borderColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.all(10),
            itemCount: ImportField.values.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final field = ImportField.values[index];
              final currentIdx = _columnMapping[field];
              final effectiveIdx = (currentIdx != null &&
                      currentIdx >= 0 &&
                      currentIdx < headers.length)
                  ? currentIdx
                  : -1;
              return LayoutBuilder(
                builder: (context, constraints) {
                  final labelWidget = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          field.label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (field.isRequired)
                        const Text(
                          ' *',
                          style: TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  );
                  final dropdownWidget = DropdownButtonFormField<int>(
                    value: effectiveIdx,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: -1,
                        child: Text(
                          '(غير مستخدم)',
                          style: TextStyle(color: Colors.grey),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (var i = 0; i < headers.length; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(
                            headers[i].isNotEmpty ? headers[i] : 'عمود ${i + 1}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _columnMapping[field] =
                            (val == null || val < 0) ? null : val;
                      });
                    },
                  );

                  if (constraints.maxWidth < 360) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        labelWidget,
                        const SizedBox(height: 4),
                        dropdownWidget,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      SizedBox(width: 150, child: labelWidget),
                      const SizedBox(width: 10),
                      Expanded(child: dropdownWidget),
                    ],
                  );
                },
              );
            },
          ),
        ),

        if (_errorMessage != null) ...[
          const SizedBox(height: 10),
          Text(
            _errorMessage!,
            style: const TextStyle(color: Colors.red, fontSize: 13),
          ),
        ],
      ],
    );
  }

  Widget _buildProgressStep() {
    final progress = _totalCount > 0 ? _doneCount / _totalCount : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 16),
          Text(
            'جارٍ استيراد $_doneCount من $_totalCount...',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'يرجى عدم إغلاق هذه النافذة حتى تكتمل العملية.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryStep() {
    final summary = _summary;
    if (summary == null) return const SizedBox.shrink();
    final errors = summary.allErrors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildMetricChip(
              label: 'تم الاستيراد',
              count: summary.importedCount,
              color: Colors.green.shade700,
            ),
            _buildMetricChip(
              label: 'مكرر',
              count: summary.duplicateRows.length,
              color: Colors.orange.shade800,
            ),
            _buildMetricChip(
              label: 'غير صالح',
              count: summary.invalidRows.length,
              color: Colors.red.shade700,
            ),
            _buildMetricChip(
              label: 'فشل',
              count: summary.failedRows.length,
              color: Colors.brown.shade700,
            ),
          ],
        ),
        if (errors.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                'تفاصيل الصفوف المستبعدة (${errors.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.table_chart_outlined, size: 16),
                    label: const Text('تقرير Excel'),
                    onPressed: _isBusy
                        ? null
                        : () => _downloadErrorReport(asCsv: false),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.description_outlined, size: 16),
                    label: const Text('تقرير CSV'),
                    onPressed: _isBusy
                        ? null
                        : () => _downloadErrorReport(asCsv: true),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            constraints: const BoxConstraints(maxHeight: 240),
            decoration: BoxDecoration(
              border: Border.all(color: AppTheme.borderColor),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.all(10),
              itemCount: errors.length,
              separatorBuilder: (_, __) => const Divider(height: 14),
              itemBuilder: (context, index) {
                final err = errors[index];
                final Color badgeColor;
                switch (err.category) {
                  case ImportErrorCategory.duplicate:
                    badgeColor = Colors.orange.shade800;
                    break;
                  case ImportErrorCategory.invalid:
                    badgeColor = Colors.red.shade700;
                    break;
                  case ImportErrorCategory.failed:
                    badgeColor = Colors.brown.shade700;
                    break;
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${err.category.label} • صف ${err.rowNumber}',
                            style: TextStyle(
                              color: badgeColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        if (err.rawName.isNotEmpty)
                          Text(
                            err.rawName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        if (err.rawPhone.isNotEmpty)
                          Text(
                            err.rawPhone,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              color: Colors.grey.shade700,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      err.reason,
                      style: TextStyle(
                        color: Colors.grey.shade800,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ] else ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.green.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.green.shade700),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('تم استيراد جميع الصفوف بنجاح دون أخطاء.'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMetricChip({
    required String label,
    required int count,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildActions({
    required AppUser admin,
    required String effectiveDefaultSalesId,
    required ImportValidationResult? validation,
  }) {
    if (_step == 2) return const [];
    if (_step == 3) {
      return [
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('إغلاق'),
        ),
      ];
    }
    if (_step == 0) {
      return [
        OutlinedButton(
          onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
      ];
    }

    final validCount = validation?.validRows.length ?? 0;
    final hasAnyToProcess = validation != null &&
        (validation.validRows.isNotEmpty ||
            validation.duplicateRows.isNotEmpty ||
            validation.invalidRows.isNotEmpty);

    return [
      OutlinedButton(
        onPressed: _isBusy ? null : () => setState(() => _step = 0),
        child: const Text('رجوع'),
      ),
      ElevatedButton.icon(
        icon: const Icon(Icons.upload_outlined, size: 18),
        label: Text('بدء الاستيراد ($validCount)'),
        onPressed: (!hasAnyToProcess ||
                effectiveDefaultSalesId.isEmpty ||
                validCount == 0)
            ? null
            : () => _startImport(actor: admin, validation: validation),
      ),
    ];
  }
}
