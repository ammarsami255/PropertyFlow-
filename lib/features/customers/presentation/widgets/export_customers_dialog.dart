import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/theme/app_theme.dart';
import '../../data/customer_import_export_service.dart';
import '../../data/file_export_helper.dart';
import '../../domain/customer_model.dart';

typedef ExportFileSaver = Future<bool> Function({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
});

enum _ExportFormat { csv, xlsx }

class ExportCustomersDialog extends StatefulWidget {
  final List<Customer> customers;
  final Map<String, String> salesMap;
  final String? defaultSalesLabel;
  final String viewLabel;
  final ExportFileSaver? onSaveFile;

  const ExportCustomersDialog({
    super.key,
    required this.customers,
    required this.salesMap,
    this.defaultSalesLabel,
    this.viewLabel = 'العملاء المعروضون',
    this.onSaveFile,
  });

  @override
  State<ExportCustomersDialog> createState() => _ExportCustomersDialogState();
}

class _ExportCustomersDialogState extends State<ExportCustomersDialog> {
  _ExportFormat _format = _ExportFormat.xlsx;
  final Set<ExportField> _selectedFields =
      Set<ExportField>.from(ExportFieldMeta.defaultSelection);
  bool _isExporting = false;
  String? _errorMessage;

  Future<void> _handleExport() async {
    if (_selectedFields.isEmpty || widget.customers.isEmpty || _isExporting) {
      return;
    }

    setState(() {
      _isExporting = true;
      _errorMessage = null;
    });

    final orderedFields = ExportField.values
        .where(_selectedFields.contains)
        .toList();

    try {
      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final Uint8List bytes;
      final String fileName;
      final String mimeType;

      if (_format == _ExportFormat.csv) {
        bytes = CustomerImportExportService.exportCustomersCsv(
          customers: widget.customers,
          fields: orderedFields,
          salesMap: widget.salesMap,
          defaultSalesLabel: widget.defaultSalesLabel,
        );
        fileName = 'customers_$stamp.csv';
        mimeType = CustomerImportExportService.csvMimeType;
      } else {
        bytes = CustomerImportExportService.exportCustomersExcel(
          customers: widget.customers,
          fields: orderedFields,
          salesMap: widget.salesMap,
          defaultSalesLabel: widget.defaultSalesLabel,
        );
        fileName = 'customers_$stamp.xlsx';
        mimeType = CustomerImportExportService.xlsxMimeType;
      }

      final saver = widget.onSaveFile ?? saveExportedFile;
      final completed = await saver(
        bytes: bytes,
        fileName: fileName,
        mimeType: mimeType,
      );

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(completed);

      if (completed) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'تم تصدير ${widget.customers.length} عميل (${_format == _ExportFormat.csv ? 'CSV' : 'Excel'}) بنجاح',
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );
      } else {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('تم إلغاء حفظ أو مشاركة الملف'),
          ),
        );
      }
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _errorMessage = 'تعذر إنشاء أو تصدير الملف، يرجى المحاولة مرة أخرى';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final dialogWidth = screenWidth < 540 ? screenWidth - 32 : 520.0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            const Icon(Icons.download_outlined, color: AppTheme.primaryColor),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'تصدير العملاء',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 20),
              tooltip: 'إغلاق',
              onPressed: _isExporting ? null : () => Navigator.of(context).pop(),
            ),
          ],
        ),
        content: SizedBox(
          width: dialogWidth,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Count Banner
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.primaryColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        size: 18,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${widget.viewLabel}: سيتم تصدير ${widget.customers.length} عميل مطابق للفلاتر الحالية.',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Format Selector
                const Text(
                  'صيغة الملف',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Excel (.xlsx)'),
                      avatar: const Icon(Icons.table_chart_outlined, size: 18),
                      selected: _format == _ExportFormat.xlsx,
                      onSelected: _isExporting
                          ? null
                          : (_) => setState(() => _format = _ExportFormat.xlsx),
                    ),
                    ChoiceChip(
                      label: const Text('CSV (UTF-8)'),
                      avatar: const Icon(Icons.description_outlined, size: 18),
                      selected: _format == _ExportFormat.csv,
                      onSelected: _isExporting
                          ? null
                          : (_) => setState(() => _format = _ExportFormat.csv),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Field Selection Header
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      'الحقول المطلوبة (${_selectedFields.length}/${ExportField.values.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Wrap(
                      spacing: 4,
                      children: [
                        TextButton(
                          onPressed: _isExporting
                              ? null
                              : () => setState(() {
                                    _selectedFields
                                      ..clear()
                                      ..addAll(ExportField.values);
                                  }),
                          child: const Text('تحديد الكل'),
                        ),
                        TextButton(
                          onPressed: _isExporting
                              ? null
                              : () => setState(() {
                                    _selectedFields
                                      ..clear()
                                      ..addAll(ExportFieldMeta.defaultSelection);
                                  }),
                          child: const Text('الافتراضي'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Bounded Field Checkboxes
                Container(
                  constraints: const BoxConstraints(maxHeight: 240),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppTheme.borderColor),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: ExportField.values.map((field) {
                        final selected = _selectedFields.contains(field);
                        return FilterChip(
                          label: Text(
                            field.label,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          selected: selected,
                          visualDensity: VisualDensity.compact,
                          onSelected: _isExporting
                              ? null
                              : (checked) {
                                  setState(() {
                                    if (checked) {
                                      _selectedFields.add(field);
                                    } else {
                                      _selectedFields.remove(field);
                                    }
                                  });
                                },
                        );
                      }).toList(),
                    ),
                  ),
                ),

                if (_selectedFields.isEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'يرجى اختيار حقل واحد على الأقل للتصدير.',
                    style: TextStyle(color: Colors.red, fontSize: 12.5),
                  ),
                ],

                if (widget.customers.isEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'لا توجد بيانات مطابقة للتصدير حالياً.',
                    style: TextStyle(
                      color: Colors.orange.shade800,
                      fontSize: 12.5,
                    ),
                  ),
                ],

                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.red, fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: _isExporting ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton.icon(
            icon: _isExporting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_outlined, size: 18),
            label: Text(
              _format == _ExportFormat.csv ? 'تصدير CSV' : 'تصدير Excel',
            ),
            onPressed: (_isExporting ||
                    _selectedFields.isEmpty ||
                    widget.customers.isEmpty)
                ? null
                : _handleExport,
          ),
        ],
      ),
    );
  }
}
