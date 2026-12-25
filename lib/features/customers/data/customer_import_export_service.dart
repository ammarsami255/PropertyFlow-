import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xls;
import 'package:firebase_core/firebase_core.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/phone_utils.dart';
import '../../auth/domain/user_model.dart';
import '../../properties/domain/property_models.dart';
import '../../properties/domain/shared_unit_model.dart';
import '../domain/customer_model.dart';
import 'customer_repository.dart';

/// Supported import target fields for CSV/Excel customer imports.
enum ImportField {
  name,
  phone,
  email,
  project,
  unit,
  price,
  status,
  leadSource,
  leadSourceNote,
  lostReason,
  lostReasonNote,
  notes,
  salesAssignee,
}

extension ImportFieldMeta on ImportField {
  String get label {
    switch (this) {
      case ImportField.name:
        return 'الاسم';
      case ImportField.phone:
        return 'رقم الهاتف';
      case ImportField.email:
        return 'البريد الإلكتروني';
      case ImportField.project:
        return 'المشروع';
      case ImportField.unit:
        return 'الوحدة';
      case ImportField.price:
        return 'السعر';
      case ImportField.status:
        return 'الحالة';
      case ImportField.leadSource:
        return 'مصدر العميل';
      case ImportField.leadSourceNote:
        return 'ملاحظة المصدر';
      case ImportField.lostReason:
        return 'سبب الخسارة';
      case ImportField.lostReasonNote:
        return 'ملاحظة سبب الخسارة';
      case ImportField.notes:
        return 'الملاحظات';
      case ImportField.salesAssignee:
        return 'مسؤول المبيعات';
    }
  }

  bool get isRequired =>
      this == ImportField.name ||
      this == ImportField.phone ||
      this == ImportField.price;

  List<String> get aliases {
    switch (this) {
      case ImportField.name:
        return [
          'الاسم',
          'اسم العميل',
          'الاسم الكامل',
          'name',
          'customer name',
          'full name',
          'client name',
          'client',
        ];
      case ImportField.phone:
        return [
          'رقم الهاتف',
          'الهاتف',
          'الموبايل',
          'رقم الموبايل',
          'تليفون',
          'رقم التليفون',
          'هاتف',
          'phone',
          'mobile',
          'phone number',
          'mobile number',
          'tel',
        ];
      case ImportField.email:
        return [
          'البريد الإلكتروني',
          'البريد الالكتروني',
          'الايميل',
          'إيميل',
          'ايميل',
          'بريد',
          'email',
          'e-mail',
          'mail',
        ];
      case ImportField.project:
        return [
          'المشروع',
          'اسم المشروع',
          'مشروع',
          'project',
          'project name',
        ];
      case ImportField.unit:
        return [
          'الوحدة',
          'اسم الوحدة',
          'رقم الوحدة',
          'وحدة',
          'unit',
          'unit name',
          'unit number',
        ];
      case ImportField.price:
        return [
          'السعر',
          'المبلغ',
          'القيمة',
          'الميزانية',
          'سعر',
          'price',
          'amount',
          'budget',
          'value',
        ];
      case ImportField.status:
        return [
          'الحالة',
          'حالة العميل',
          'حالة',
          'status',
          'lead status',
          'stage',
        ];
      case ImportField.leadSource:
        return [
          'مصدر العميل',
          'المصدر',
          'مصدر',
          'lead source',
          'source',
        ];
      case ImportField.leadSourceNote:
        return [
          'ملاحظة المصدر',
          'تفاصيل المصدر',
          'ملاحظات المصدر',
          'lead source note',
          'source note',
        ];
      case ImportField.lostReason:
        return [
          'سبب الخسارة',
          'السبب',
          'سبب الرفض',
          'lost reason',
          'reason',
        ];
      case ImportField.lostReasonNote:
        return [
          'ملاحظة سبب الخسارة',
          'تفاصيل سبب الخسارة',
          'ملاحظات الخسارة',
          'lost reason note',
          'lost note',
        ];
      case ImportField.notes:
        return [
          'الملاحظات',
          'ملاحظات',
          'ملاحظة',
          'notes',
          'note',
          'comment',
          'comments',
        ];
      case ImportField.salesAssignee:
        return [
          'مسؤول المبيعات',
          'موظف المبيعات',
          'المبيعات',
          'المسؤول',
          'البائع',
          'بريد المبيعات',
          'sales',
          'sales assignee',
          'assignee',
          'sales rep',
          'sales email',
          'sales name',
          'owner',
        ];
    }
  }
}

/// Selectable customer export fields. Strictly excludes internal system fields
/// (`companyId`, `salesId`, `phoneNormalized`, `archivedBy`, `id`).
enum ExportField {
  name,
  phone,
  email,
  status,
  price,
  projectName,
  unitName,
  leadSource,
  leadSourceNote,
  lostReason,
  lostReasonNote,
  nextFollowUpAt,
  followUpType,
  followUpNote,
  notes,
  salesName,
  isArchived,
  createdAt,
}

extension ExportFieldMeta on ExportField {
  String get label {
    switch (this) {
      case ExportField.name:
        return 'الاسم';
      case ExportField.phone:
        return 'رقم الهاتف';
      case ExportField.email:
        return 'البريد الإلكتروني';
      case ExportField.status:
        return 'الحالة';
      case ExportField.price:
        return 'السعر';
      case ExportField.projectName:
        return 'المشروع';
      case ExportField.unitName:
        return 'الوحدة';
      case ExportField.leadSource:
        return 'مصدر العميل';
      case ExportField.leadSourceNote:
        return 'ملاحظة المصدر';
      case ExportField.lostReason:
        return 'سبب الخسارة';
      case ExportField.lostReasonNote:
        return 'ملاحظة سبب الخسارة';
      case ExportField.nextFollowUpAt:
        return 'موعد المتابعة';
      case ExportField.followUpType:
        return 'نوع المتابعة';
      case ExportField.followUpNote:
        return 'ملاحظة المتابعة';
      case ExportField.notes:
        return 'الملاحظات';
      case ExportField.salesName:
        return 'مسؤول المبيعات';
      case ExportField.isArchived:
        return 'مؤرشف';
      case ExportField.createdAt:
        return 'تاريخ الإضافة';
    }
  }

  static const List<ExportField> defaultSelection = [
    ExportField.name,
    ExportField.phone,
    ExportField.email,
    ExportField.status,
    ExportField.price,
    ExportField.projectName,
    ExportField.unitName,
    ExportField.leadSource,
    ExportField.nextFollowUpAt,
    ExportField.notes,
    ExportField.salesName,
    ExportField.createdAt,
  ];
}

/// Raw parsed spreadsheet/CSV row preserving original 1-based row number and
/// raw typed cell values (e.g., `int`/`double` from Excel numeric cells).
class ParsedImportRow {
  final int rowNumber;
  final List<Object?> cells;

  const ParsedImportRow({
    required this.rowNumber,
    required this.cells,
  });
}

class ParsedImportTable {
  final List<String> headers;
  final List<ParsedImportRow> rows;

  const ParsedImportTable({
    required this.headers,
    required this.rows,
  });

  bool get isEmpty => headers.isEmpty;
}

enum ImportErrorCategory {
  duplicate,
  invalid,
  failed,
}

extension ImportErrorCategoryMeta on ImportErrorCategory {
  String get label {
    switch (this) {
      case ImportErrorCategory.duplicate:
        return 'مكرر';
      case ImportErrorCategory.invalid:
        return 'غير صالح';
      case ImportErrorCategory.failed:
        return 'فشل';
    }
  }
}

class ImportErrorRow {
  final int rowNumber;
  final String rawName;
  final String rawPhone;
  final ImportErrorCategory category;
  final String reason;

  const ImportErrorRow({
    required this.rowNumber,
    required this.rawName,
    required this.rawPhone,
    required this.category,
    required this.reason,
  });
}

class ValidatedImportRow {
  final int rowNumber;
  final String rawPhone;
  final String name;
  final String phoneForStorage;
  final String phoneNormalized;
  final String? email;
  final String status;
  final String? projectId;
  final String? projectName;
  final String? unitId;
  final String? unitName;
  final double price;
  final String? notes;
  final String? leadSource;
  final String? leadSourceNote;
  final String? lostReason;
  final String? lostReasonNote;
  final String salesId;

  const ValidatedImportRow({
    required this.rowNumber,
    required this.rawPhone,
    required this.name,
    required this.phoneForStorage,
    required this.phoneNormalized,
    this.email,
    required this.status,
    this.projectId,
    this.projectName,
    this.unitId,
    this.unitName,
    required this.price,
    this.notes,
    this.leadSource,
    this.leadSourceNote,
    this.lostReason,
    this.lostReasonNote,
    required this.salesId,
  });
}

class ImportValidationResult {
  final List<ValidatedImportRow> validRows;
  final List<ImportErrorRow> duplicateRows;
  final List<ImportErrorRow> invalidRows;

  const ImportValidationResult({
    required this.validRows,
    required this.duplicateRows,
    required this.invalidRows,
  });

  int get totalRows =>
      validRows.length + duplicateRows.length + invalidRows.length;
}

class ImportSummary {
  final int importedCount;
  final List<ImportErrorRow> duplicateRows;
  final List<ImportErrorRow> invalidRows;
  final List<ImportErrorRow> failedRows;

  const ImportSummary({
    required this.importedCount,
    required this.duplicateRows,
    required this.invalidRows,
    required this.failedRows,
  });

  List<ImportErrorRow> get allErrors {
    final combined = <ImportErrorRow>[
      ...duplicateRows,
      ...invalidRows,
      ...failedRows,
    ];
    combined.sort((a, b) => a.rowNumber.compareTo(b.rowNumber));
    return combined;
  }

  bool get hasErrors => allErrors.isNotEmpty;
}

/// Pure-Dart service for customer CSV & Excel `.xlsx` import/export.
class CustomerImportExportService {
  static const String utf8Bom = '\uFEFF';
  static const String csvMimeType = 'text/csv;charset=utf-8';
  static const String xlsxMimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static final Csv _csvWriter = Csv(
    fieldDelimiter: ',',
    lineDelimiter: '\r\n',
    addBom: false,
  );

  static final Csv _csvReader = Csv(
    fieldDelimiter: ',',
    lineDelimiter: '\r\n',
    autoDetect: true,
    skipEmptyLines: false,
    skipEmptyLinesGreedy: false,
    dynamicTyping: false,
  );

  // ---------------------------------------------------------------------------
  // Phone preprocessing (import-only; does NOT weaken manual PhoneUtils)
  // ---------------------------------------------------------------------------

  /// Repairs numeric / Excel-formatted phone values (e.g. `1012345678`,
  /// `1012345678.0`, `201012345678.0`, `1.012345678E9`, Arabic-Indic digits)
  /// and validates using [PhoneUtils.normalizeEgyptianPhone].
  ///
  /// Returns canonical `201XXXXXXXXX` (12 digits) or `null` if invalid.
  static String? preprocessImportPhone(Object? raw) {
    if (raw == null) return null;

    String text;
    if (raw is int) {
      if (raw < 0) return null;
      text = raw.toString();
    } else if (raw is double) {
      if (!raw.isFinite || raw < 0) return null;
      if (raw != raw.roundToDouble()) return null;
      text = raw.round().toString();
    } else {
      text = raw.toString();
    }

    text = PhoneUtils.normalizeDigits(text).trim();
    if (text.isEmpty) return null;

    // Expand integer-valued scientific notation precisely (e.g. 1.012345678E9)
    final sciMatch =
        RegExp(r'^(\d+)(?:\.(\d+))?[eE]\+?(\d+)$').firstMatch(text);
    if (sciMatch != null) {
      final intPart = sciMatch.group(1)!;
      final fracPart = sciMatch.group(2) ?? '';
      final exp = int.tryParse(sciMatch.group(3)!);
      if (exp == null || exp < 0 || exp > 18) return null;
      final combined = intPart + fracPart;
      if (exp >= fracPart.length) {
        text = combined + ('0' * (exp - fracPart.length));
      } else {
        final splitAt = intPart.length + exp;
        final whole = combined.substring(0, splitAt);
        final rem = combined.substring(splitAt);
        if (!RegExp(r'^0*$').hasMatch(rem)) return null;
        text = whole;
      }
    } else if (RegExp(r'^\d+\.0+$').hasMatch(text)) {
      // Strip trailing Excel decimal `.0` / `.00`
      text = text.substring(0, text.indexOf('.'));
    } else if (RegExp(r'^\d+\.\d*[1-9]\d*$').hasMatch(text)) {
      // Reject non-integer decimals
      return null;
    }

    // Reject stray letters after scientific notation has already been handled
    if (RegExp(r'[a-zA-Z\u0600-\u06FF]').hasMatch(text)) {
      return null;
    }

    // Prepend leading '0' for 10-digit Egyptian mobile stripped by Excel
    final digitsOnly = text.replaceAll(RegExp(r'\D'), '');
    if (digitsOnly.length == 10 &&
        RegExp(r'^1[0125]\d{8}$').hasMatch(digitsOnly)) {
      text = '0$digitsOnly';
    }

    return PhoneUtils.normalizeEgyptianPhone(text);
  }

  /// Converts a raw spreadsheet/CSV cell object to a trimmed display string.
  static String cellAsString(Object? value) {
    if (value == null) return '';
    if (value is String) return value.trim();
    if (value is int) return value.toString();
    if (value is double) {
      if (!value.isFinite) return '';
      if (value == value.roundToDouble()) return value.round().toString();
      return value.toString().trim();
    }
    if (value is DateTime) return _formatDateTime(value);
    return value.toString().trim();
  }

  // ---------------------------------------------------------------------------
  // File parsing (CSV & Excel .xlsx)
  // ---------------------------------------------------------------------------

  /// Parses CSV or Excel `.xlsx` bytes based on [fileName] extension.
  static ParsedImportTable parseFileBytes({
    required Uint8List bytes,
    required String fileName,
  }) {
    final lower = fileName.trim().toLowerCase();
    if (lower.endsWith('.csv')) {
      return parseCsvBytes(bytes);
    }
    if (lower.endsWith('.xlsx')) {
      return parseExcelBytes(bytes);
    }
    throw const FormatException(
      'صيغة الملف غير مدعومة. يرجى اختيار ملف CSV أو Excel (.xlsx).',
    );
  }

  /// Decodes UTF-8 CSV bytes (stripping optional UTF-8 BOM) into a table.
  static ParsedImportTable parseCsvBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      return const ParsedImportTable(headers: [], rows: []);
    }
    String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      throw const FormatException(
        'تعذر قراءة ملف CSV بترميز UTF-8. يرجى حفظ الملف بصيغة CSV UTF-8.',
      );
    }
    return parseCsvString(text);
  }

  /// Parses a CSV string (stripping leading UTF-8 BOM `\uFEFF` if present).
  static ParsedImportTable parseCsvString(String input) {
    var content = input;
    while (content.startsWith(utf8Bom)) {
      content = content.substring(1);
    }
    if (content.trim().isEmpty) {
      return const ParsedImportTable(headers: [], rows: []);
    }

    final decodedRows = _csvReader.decode(content);
    List<String>? headers;
    final dataRows = <ParsedImportRow>[];

    for (var i = 0; i < decodedRows.length; i++) {
      final rawRow = decodedRows[i];
      final rowValues = rawRow.map<Object?>((cell) => cell).toList();
      final isBlank =
          rowValues.every((cell) => cellAsString(cell).isEmpty);
      if (isBlank) continue;

      if (headers == null) {
        headers = rowValues
            .map((cell) => _stripBom(cellAsString(cell)))
            .toList();
      } else {
        dataRows.add(ParsedImportRow(rowNumber: i + 1, cells: rowValues));
      }
    }

    return ParsedImportTable(
      headers: headers ?? const [],
      rows: dataRows,
    );
  }

  /// Parses an Excel `.xlsx` file from raw bytes, preserving numeric/date types.
  static ParsedImportTable parseExcelBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      return const ParsedImportTable(headers: [], rows: []);
    }

    xls.Excel workbook;
    try {
      workbook = xls.Excel.decodeBytes(bytes);
    } catch (_) {
      throw const FormatException(
        'تعذر قراءة ملف Excel. تأكد من أن الملف بصيغة .xlsx صالحة.',
      );
    }

    final defaultSheetName = workbook.getDefaultSheet();
    xls.Sheet? sheet;
    if (defaultSheetName != null &&
        workbook.tables.containsKey(defaultSheetName)) {
      sheet = workbook.tables[defaultSheetName];
    }
    sheet ??= workbook.tables.values.cast<xls.Sheet?>().firstWhere(
          (s) => s != null && s.rows.isNotEmpty,
          orElse: () => null,
        );

    if (sheet == null || sheet.rows.isEmpty) {
      return const ParsedImportTable(headers: [], rows: []);
    }

    List<String>? headers;
    final dataRows = <ParsedImportRow>[];

    for (var r = 0; r < sheet.rows.length; r++) {
      final rowCells = sheet.rows[r];
      final values = rowCells
          .map<Object?>((cell) => extractExcelCellValue(cell?.value))
          .toList();
      final isBlank = values.every((v) => cellAsString(v).isEmpty);
      if (isBlank) continue;

      if (headers == null) {
        headers = values
            .map((v) => _stripBom(cellAsString(v)))
            .toList();
      } else {
        dataRows.add(ParsedImportRow(rowNumber: r + 1, cells: values));
      }
    }

    return ParsedImportTable(
      headers: headers ?? const [],
      rows: dataRows,
    );
  }

  /// Extracts a typed Dart value from an `excel` package [xls.CellValue].
  static Object? extractExcelCellValue(xls.CellValue? value) {
    if (value == null) return null;
    if (value is xls.TextCellValue) {
      return _flattenTextSpan(value.value);
    }
    if (value is xls.IntCellValue) {
      return value.value;
    }
    if (value is xls.DoubleCellValue) {
      return value.value;
    }
    if (value is xls.BoolCellValue) {
      return value.value ? 'true' : 'false';
    }
    if (value is xls.DateCellValue) {
      final y = value.year.toString().padLeft(4, '0');
      final m = value.month.toString().padLeft(2, '0');
      final d = value.day.toString().padLeft(2, '0');
      return '$y-$m-$d';
    }
    if (value is xls.DateTimeCellValue) {
      final dt = DateTime(
        value.year,
        value.month,
        value.day,
        value.hour,
        value.minute,
        value.second,
      );
      return _formatDateTime(dt);
    }
    if (value is xls.TimeCellValue) {
      final h = value.hour.toString().padLeft(2, '0');
      final min = value.minute.toString().padLeft(2, '0');
      return '$h:$min';
    }
    if (value is xls.FormulaCellValue) {
      return value.formula;
    }
    return value.toString();
  }

  static String _flattenTextSpan(xls.TextSpan span) {
    final buffer = StringBuffer();
    if (span.text != null) {
      buffer.write(span.text);
    }
    final children = span.children;
    if (children != null) {
      for (final child in children) {
        buffer.write(_flattenTextSpan(child));
      }
    }
    return buffer.toString();
  }

  // ---------------------------------------------------------------------------
  // Column auto-mapping
  // ---------------------------------------------------------------------------

  /// Maps each [ImportField] to the best matching header column index using
  /// Arabic and English header aliases. Each column index is assigned at most
  /// once.
  static Map<ImportField, int?> autoMapColumns(List<String> headers) {
    final mapping = <ImportField, int?>{
      for (final field in ImportField.values) field: null,
    };
    final usedIndices = <int>{};
    final normalizedHeaders =
        headers.map(_normalizeHeader).toList();

    // Pass 1: exact alias matches
    for (final field in ImportField.values) {
      final normalizedAliases =
          field.aliases.map(_normalizeHeader).toSet();
      for (var i = 0; i < normalizedHeaders.length; i++) {
        if (usedIndices.contains(i)) continue;
        final h = normalizedHeaders[i];
        if (h.isEmpty) continue;
        if (normalizedAliases.contains(h)) {
          mapping[field] = i;
          usedIndices.add(i);
          break;
        }
      }
    }

    return mapping;
  }

  // ---------------------------------------------------------------------------
  // Validation & reference matching
  // ---------------------------------------------------------------------------

  /// Validates parsed rows according to the chosen column mapping, company
  /// references (local projects/units + active shared units), assignee list,
  /// and in-file duplicate phone detection.
  static ImportValidationResult validateRows({
    required ParsedImportTable table,
    required Map<ImportField, int?> columnMapping,
    required String companyId,
    required String defaultSalesId,
    required List<AppUser> availableAssignees,
    required List<Project> localProjects,
    required List<Unit> localUnits,
    List<SharedUnitModel> sharedUnits = const [],
  }) {
    final validRows = <ValidatedImportRow>[];
    final duplicateRows = <ImportErrorRow>[];
    final invalidRows = <ImportErrorRow>[];
    final seenPhones = <String, int>{};

    // Active eligible assignees inside this company
    final activeAssignees = availableAssignees
        .where((u) =>
            u.isActive &&
            u.companyId == companyId &&
            (u.isAdmin || u.isSales))
        .toList();

    final assigneeByEmail = <String, AppUser>{};
    final assigneeByName = <String, AppUser>{};
    for (final user in activeAssignees) {
      final emailKey = user.email.trim().toLowerCase();
      if (emailKey.isNotEmpty) assigneeByEmail[emailKey] = user;
      final nameKey = _normalizeKey(user.name);
      if (nameKey.isNotEmpty) assigneeByName[nameKey] = user;
    }

    // Active local projects/units + shared units lookup
    final localProjectByName = <String, Project>{
      for (final p in localProjects)
        if (_normalizeKey(p.name).isNotEmpty) _normalizeKey(p.name): p,
    };
    final activeSharedUnits = sharedUnits.where((u) => !u.isDeleted).toList();
    final deletedSharedUnits = sharedUnits.where((u) => u.isDeleted).toList();

    Object? rawCell(ParsedImportRow row, ImportField field) {
      final idx = columnMapping[field];
      if (idx == null || idx < 0 || idx >= row.cells.length) return null;
      return row.cells[idx];
    }

    String strCell(ParsedImportRow row, ImportField field) =>
        cellAsString(rawCell(row, field));

    for (final row in table.rows) {
      final rawName = strCell(row, ImportField.name);
      final rawPhoneObj = rawCell(row, ImportField.phone);
      final rawPhoneStr = cellAsString(rawPhoneObj);
      final rowErrors = <String>[];

      // 1. Name
      if (rawName.isEmpty) {
        rowErrors.add('اسم العميل مطلوب');
      } else if (rawName.length > AppConstants.maxNameLength) {
        rowErrors.add('اسم العميل أطول من الحد المسموح به');
      }

      // 2. Phone
      final phoneNormalized = preprocessImportPhone(rawPhoneObj);
      if (rawPhoneStr.isEmpty) {
        rowErrors.add('رقم الهاتف مطلوب');
      } else if (phoneNormalized == null) {
        rowErrors.add('رقم الهاتف المصري غير صالح: "$rawPhoneStr"');
      }

      // 3. Price (explicitly required & numeric)
      final rawPriceObj = rawCell(row, ImportField.price);
      final price = _parseImportPrice(rawPriceObj);
      if (cellAsString(rawPriceObj).isEmpty) {
        rowErrors.add('السعر مطلوب');
      } else if (price == null ||
          !price.isFinite ||
          price < 0 ||
          price > AppConstants.maxCustomerPrice) {
        rowErrors.add('قيمة السعر غير صالحة: "${cellAsString(rawPriceObj)}"');
      }

      // 4. Email (optional)
      final rawEmail = strCell(row, ImportField.email);
      String? cleanEmail;
      if (rawEmail.isNotEmpty) {
        if (rawEmail.length > AppConstants.maxEmailLength) {
          rowErrors.add('البريد الإلكتروني أطول من الحد المسموح به');
        } else if (!rawEmail.contains('@') || rawEmail.contains(RegExp(r'\s'))) {
          rowErrors.add('البريد الإلكتروني غير صالح: "$rawEmail"');
        } else {
          cleanEmail = rawEmail;
        }
      }

      // 5. Status (defaults to fresh when blank)
      final rawStatus = strCell(row, ImportField.status);
      final status =
          rawStatus.isEmpty ? AppConstants.statusFresh : parseStatus(rawStatus);
      if (status == null) {
        rowErrors.add('قيمة الحالة غير معروفة: "$rawStatus"');
      }

      // 6. Lead Source (optional)
      final rawLeadSource = strCell(row, ImportField.leadSource);
      String? leadSource;
      if (rawLeadSource.isNotEmpty) {
        leadSource = parseLeadSource(rawLeadSource);
        if (leadSource == null) {
          rowErrors.add('مصدر العميل غير معروف: "$rawLeadSource"');
        }
      }
      final rawLeadSourceNote = strCell(row, ImportField.leadSourceNote);
      String? leadSourceNote;
      if (rawLeadSourceNote.isNotEmpty) {
        if (rawLeadSourceNote.length > AppConstants.maxShortNoteLength) {
          rowErrors.add('ملاحظة المصدر أطول من الحد المسموح به');
        } else if (leadSource != null) {
          leadSourceNote = rawLeadSourceNote;
        }
      }

      // 7. Lost Reason (required when status == lost)
      final rawLostReason = strCell(row, ImportField.lostReason);
      final rawLostReasonNote = strCell(row, ImportField.lostReasonNote);
      String? lostReason;
      String? lostReasonNote;
      if (status == AppConstants.statusLost) {
        if (rawLostReason.isEmpty) {
          rowErrors.add(AppConstants.msgLostReasonRequired);
        } else {
          lostReason = parseLostReason(rawLostReason);
          if (lostReason == null) {
            rowErrors.add('سبب الخسارة غير معروف: "$rawLostReason"');
          }
        }
        if (rawLostReasonNote.isNotEmpty) {
          if (rawLostReasonNote.length > AppConstants.maxShortNoteLength) {
            rowErrors.add('ملاحظة سبب الخسارة أطول من الحد المسموح به');
          } else {
            lostReasonNote = rawLostReasonNote;
          }
        }
      } else if (rawLostReason.isNotEmpty &&
          parseLostReason(rawLostReason) == null) {
        rowErrors.add('سبب الخسارة غير معروف: "$rawLostReason"');
      }

      // 8. Notes (optional)
      final rawNotes = strCell(row, ImportField.notes);
      String? cleanNotes;
      if (rawNotes.isNotEmpty) {
        if (rawNotes.length > AppConstants.maxCustomerNotesLength) {
          rowErrors.add('الملاحظات أطول من الحد المسموح به');
        } else {
          cleanNotes = rawNotes;
        }
      }

      // 9. Project / Unit reference matching (local + active shared units)
      final rawProject = strCell(row, ImportField.project);
      final rawUnit = strCell(row, ImportField.unit);
      final match = _matchProjectAndUnit(
        rawProject: rawProject,
        rawUnit: rawUnit,
        localProjectByName: localProjectByName,
        localUnits: localUnits,
        activeSharedUnits: activeSharedUnits,
        deletedSharedUnits: deletedSharedUnits,
      );
      if (match.error != null) {
        rowErrors.add(match.error!);
      }

      // 10. Sales assignee (optional; falls back to defaultSalesId)
      final rawAssignee = strCell(row, ImportField.salesAssignee);
      String salesId = defaultSalesId;
      if (rawAssignee.isNotEmpty) {
        final matchedUser =
            assigneeByEmail[rawAssignee.toLowerCase()] ??
            assigneeByName[_normalizeKey(rawAssignee)];
        if (matchedUser == null) {
          rowErrors.add('مسؤول المبيعات غير موجود أو معطل: "$rawAssignee"');
        } else {
          salesId = matchedUser.uid;
        }
      } else if (salesId.trim().isEmpty) {
        rowErrors.add('لم يتم تحديد مسؤول مبيعات افتراضي');
      }

      if (rowErrors.isNotEmpty) {
        invalidRows.add(
          ImportErrorRow(
            rowNumber: row.rowNumber,
            rawName: rawName,
            rawPhone: rawPhoneStr,
            category: ImportErrorCategory.invalid,
            reason: rowErrors.join('؛ '),
          ),
        );
        continue;
      }

      // In-file duplicate detection by normalized phone
      final firstSeenRow = seenPhones[phoneNormalized!];
      if (firstSeenRow != null) {
        duplicateRows.add(
          ImportErrorRow(
            rowNumber: row.rowNumber,
            rawName: rawName,
            rawPhone: rawPhoneStr,
            category: ImportErrorCategory.duplicate,
            reason: 'رقم هاتف مكرر داخل الملف (سبق ظهوره في الصف $firstSeenRow)',
          ),
        );
        continue;
      }
      seenPhones[phoneNormalized] = row.rowNumber;

      validRows.add(
        ValidatedImportRow(
          rowNumber: row.rowNumber,
          rawPhone: rawPhoneStr,
          name: rawName,
          phoneForStorage: PhoneUtils.toLocalDisplay(phoneNormalized),
          phoneNormalized: phoneNormalized,
          email: cleanEmail,
          status: status!,
          projectId: match.projectId,
          projectName: match.projectName,
          unitId: match.unitId,
          unitName: match.unitName,
          price: price!,
          notes: cleanNotes,
          leadSource: leadSource,
          leadSourceNote: leadSourceNote,
          lostReason: lostReason,
          lostReasonNote: lostReasonNote,
          salesId: salesId,
        ),
      );
    }

    return ImportValidationResult(
      validRows: validRows,
      duplicateRows: duplicateRows,
      invalidRows: invalidRows,
    );
  }

  /// Formats a shared unit display name identically to `AddCustomerDialog`.
  static String formatSharedUnitName(SharedUnitModel unit) {
    return unit.developerName.isNotEmpty
        ? '${unit.developerName} - ${unit.unitNumber} (${unit.unitType})'
        : '${unit.unitNumber} (${unit.unitType})';
  }

  static _ReferenceMatch _matchProjectAndUnit({
    required String rawProject,
    required String rawUnit,
    required Map<String, Project> localProjectByName,
    required List<Unit> localUnits,
    required List<SharedUnitModel> activeSharedUnits,
    required List<SharedUnitModel> deletedSharedUnits,
  }) {
    final projKey = _normalizeKey(rawProject);
    final unitKey = _normalizeKey(rawUnit);

    if (projKey.isEmpty && unitKey.isEmpty) {
      return const _ReferenceMatch();
    }

    // Case A: Unit specified (with or without project)
    if (unitKey.isNotEmpty) {
      final activeMatches = <_ReferenceMatch>[];

      // 1. Local active units
      for (final u in localUnits) {
        if (_normalizeKey(u.name) != unitKey) continue;
        if (projKey.isEmpty || _normalizeKey(u.projectName) == projKey) {
          activeMatches.add(
            _ReferenceMatch(
              projectId: u.projectId,
              projectName: u.projectName,
              unitId: u.id,
              unitName: u.name,
            ),
          );
        }
      }

      // 2. Active shared units (match raw unitNumber OR formatted display name)
      for (final su in activeSharedUnits) {
        final formattedName = formatSharedUnitName(su);
        final matchesUnit = _normalizeKey(su.unitNumber) == unitKey ||
            _normalizeKey(formattedName) == unitKey;
        if (!matchesUnit) continue;
        if (projKey.isEmpty || _normalizeKey(su.projectName) == projKey) {
          activeMatches.add(
            _ReferenceMatch(
              projectId: su.sourceProjectId,
              projectName: su.projectName,
              unitId: su.sourceUnitId,
              unitName: formattedName,
            ),
          );
        }
      }

      if (activeMatches.length == 1) {
        return activeMatches.first;
      }
      if (activeMatches.length > 1) {
        return _ReferenceMatch(
          error: projKey.isEmpty
              ? 'رقم الوحدة مطابق لأكثر من مشروع، يرجى تحديد اسم المشروع'
              : 'توجد أكثر من وحدة نشطة مطابقة للاسم "$rawUnit" ضمن المشروع "$rawProject"',
        );
      }

      // 3. Detect deleted shared unit match
      for (final su in deletedSharedUnits) {
        final formattedName = formatSharedUnitName(su);
        final matchesUnit = _normalizeKey(su.unitNumber) == unitKey ||
            _normalizeKey(formattedName) == unitKey;
        if (!matchesUnit) continue;
        if (projKey.isEmpty || _normalizeKey(su.projectName) == projKey) {
          return _ReferenceMatch(
            error: 'الوحدة "$rawUnit" محذوفة من المطور ولا يمكن استيرادها',
          );
        }
      }

      if (projKey.isNotEmpty) {
        return _ReferenceMatch(
          error:
              'الوحدة "$rawUnit" غير موجودة ضمن المشروع النشط "$rawProject"',
        );
      }
      return _ReferenceMatch(
        error: 'الوحدة "$rawUnit" غير موجودة ضمن الوحدات النشطة',
      );
    }

    // Case B: Project specified without unit
    final localProject = localProjectByName[projKey];
    if (localProject != null) {
      return _ReferenceMatch(
        projectId: localProject.id,
        projectName: localProject.name,
      );
    }

    for (final su in activeSharedUnits) {
      if (_normalizeKey(su.projectName) == projKey) {
        return _ReferenceMatch(
          projectId: su.sourceProjectId,
          projectName: su.projectName,
        );
      }
    }

    for (final su in deletedSharedUnits) {
      if (_normalizeKey(su.projectName) == projKey) {
        return _ReferenceMatch(
          error: 'المشروع "$rawProject" محذوف من المطور ولا يمكن استيراده',
        );
      }
    }

    return _ReferenceMatch(
      error: 'المشروع "$rawProject" غير موجود ضمن المشاريع النشطة',
    );
  }

  // ---------------------------------------------------------------------------
  // Enum label / key parsers
  // ---------------------------------------------------------------------------

  static String? parseStatus(String raw) {
    final key = _normalizeKey(raw);
    if (key.isEmpty) return null;
    for (final st in AppConstants.allStatuses) {
      if (_normalizeKey(st) == key ||
          _normalizeKey(AppConstants.statusLabel(st)) == key) {
        return st;
      }
    }
    switch (key) {
      case 'follow up':
      case 'followup':
      case 'متابعه':
        return AppConstants.statusFollowUp;
      case 'مكتمل':
      case 'بيع':
      case 'تم البيع':
      case 'مغلق':
        return AppConstants.statusClosed;
      case 'خساره':
      case 'مفقود':
        return AppConstants.statusLost;
      case 'تمالتواصل':
        return AppConstants.statusContacted;
      default:
        return null;
    }
  }

  static String? parseLeadSource(String raw) {
    final key = _normalizeKey(raw);
    if (key.isEmpty) return null;
    for (final src in AppConstants.allLeadSources) {
      if (_normalizeKey(src) == key ||
          _normalizeKey(AppConstants.leadSourceLabel(src)) == key) {
        return src;
      }
    }
    switch (key) {
      case 'cold call':
      case 'coldcall':
        return AppConstants.leadSourceColdCall;
      case 'walk in':
      case 'walkin':
      case 'زياره مباشره':
        return AppConstants.leadSourceWalkIn;
      case 'توصيه':
        return AppConstants.leadSourceReferral;
      case 'الموقع الالكتروني':
      case 'موقع الكتروني':
      case 'الموقع':
        return AppConstants.leadSourceWebsite;
      case 'اخري':
      case 'اخرى':
        return AppConstants.leadSourceOther;
      default:
        return null;
    }
  }

  static String? parseLostReason(String raw) {
    final key = _normalizeKey(raw);
    if (key.isEmpty) return null;
    for (final r in AppConstants.allLostReasons) {
      if (_normalizeKey(r) == key ||
          _normalizeKey(AppConstants.lostReasonLabel(r)) == key) {
        return r;
      }
    }
    switch (key) {
      case 'price too high':
      case 'سعر مرتفع':
        return AppConstants.lostReasonPriceTooHigh;
      case 'payment plan':
      case 'خطه السداد غير مناسبه':
        return AppConstants.lostReasonPaymentPlan;
      case 'not interested':
        return AppConstants.lostReasonNotInterested;
      case 'bought competitor':
      case 'اشترى من منافس':
        return AppConstants.lostReasonBoughtCompetitor;
      case 'no answer':
        return AppConstants.lostReasonNoAnswer;
      case 'اخري':
      case 'اخرى':
        return AppConstants.lostReasonOther;
      default:
        return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Import execution (Admin-only, via CustomerRepository.addCustomer)
  // ---------------------------------------------------------------------------

  /// Executes import sequentially through [CustomerRepository.addCustomer] so
  /// `phone_registry`, validation, and activity logging are strictly enforced.
  /// One duplicate or failed row never stops remaining rows.
  static Future<ImportSummary> executeImport({
    required AppUser actor,
    required ImportValidationResult validation,
    required CustomerRepository repository,
    void Function(int done, int total)? onProgress,
  }) async {
    if (!actor.isAdmin || !actor.isActive) {
      throw const FormatException(AppConstants.msgArchivePermissionDenied);
    }

    final actorId = actor.uid;
    final actorName = CustomerRepository.actorNameFor(actor);
    final duplicateRows = List<ImportErrorRow>.from(validation.duplicateRows);
    final invalidRows = List<ImportErrorRow>.from(validation.invalidRows);
    final failedRows = <ImportErrorRow>[];

    var importedCount = 0;
    final total = validation.validRows.length;
    onProgress?.call(0, total);

    for (var i = 0; i < total; i++) {
      final row = validation.validRows[i];
      try {
        await repository.addCustomer(
          companyId: actor.companyId,
          salesId: row.salesId,
          isAdmin: true,
          name: row.name,
          rawPhone: row.phoneForStorage,
          email: row.email,
          status: row.status,
          projectId: row.projectId,
          projectName: row.projectName,
          unitId: row.unitId,
          unitName: row.unitName,
          price: row.price,
          notes: row.notes,
          leadSource: row.leadSource,
          leadSourceNote: row.leadSourceNote,
          lostReason: row.lostReason,
          lostReasonNote: row.lostReasonNote,
          actorId: actorId,
          actorName: actorName,
        );
        importedCount++;
      } on DuplicatePhoneException catch (e) {
        duplicateRows.add(
          ImportErrorRow(
            rowNumber: row.rowNumber,
            rawName: row.name,
            rawPhone: row.rawPhone,
            category: ImportErrorCategory.duplicate,
            reason: e.message,
          ),
        );
      } on FormatException catch (e) {
        invalidRows.add(
          ImportErrorRow(
            rowNumber: row.rowNumber,
            rawName: row.name,
            rawPhone: row.rawPhone,
            category: ImportErrorCategory.invalid,
            reason: e.message,
          ),
        );
      } on FirebaseException catch (e) {
        failedRows.add(
          ImportErrorRow(
            rowNumber: row.rowNumber,
            rawName: row.name,
            rawPhone: row.rawPhone,
            category: ImportErrorCategory.failed,
            reason: (e.code == 'permission-denied' || e.code == 'unauthenticated')
                ? AppConstants.msgArchivePermissionDenied
                : (e.message ?? AppConstants.msgGenericError),
          ),
        );
      } catch (e) {
        failedRows.add(
          ImportErrorRow(
            rowNumber: row.rowNumber,
            rawName: row.name,
            rawPhone: row.rawPhone,
            category: ImportErrorCategory.failed,
            reason: '${AppConstants.msgGenericError}: $e',
          ),
        );
      }

      onProgress?.call(i + 1, total);
    }

    return ImportSummary(
      importedCount: importedCount,
      duplicateRows: duplicateRows,
      invalidRows: invalidRows,
      failedRows: failedRows,
    );
  }

  // ---------------------------------------------------------------------------
  // Templates & Error Reports (UTF-8 BOM on CSV, no fake customer rows)
  // ---------------------------------------------------------------------------

  static Uint8List buildTemplateCsv() {
    final headers = ImportField.values.map((f) => f.label).toList();
    return _encodeCsv([headers]);
  }

  static Uint8List buildTemplateExcel() {
    final headers = ImportField.values.map((f) => f.label).toList();
    return _encodeExcel('Customers', [headers]);
  }

  static Uint8List buildErrorReportCsv(ImportSummary summary) {
    final rows = _errorReportRows(summary);
    return _encodeCsv(rows);
  }

  static Uint8List buildErrorReportExcel(ImportSummary summary) {
    final rows = _errorReportRows(summary);
    return _encodeExcel('ImportErrors', rows);
  }

  static List<List<dynamic>> _errorReportRows(ImportSummary summary) {
    final rows = <List<dynamic>>[
      ['رقم الصف', 'الاسم', 'رقم الهاتف', 'التصنيف', 'السبب'],
    ];
    for (final err in summary.allErrors) {
      rows.add([
        err.rowNumber,
        err.rawName,
        err.rawPhone,
        err.category.label,
        err.reason,
      ]);
    }
    return rows;
  }

  // ---------------------------------------------------------------------------
  // Export (CSV UTF-8 BOM & Excel .xlsx — zero internal system fields)
  // ---------------------------------------------------------------------------

  static Uint8List exportCustomersCsv({
    required List<Customer> customers,
    required List<ExportField> fields,
    required Map<String, String> salesMap,
    String? defaultSalesLabel,
  }) {
    final rows = _buildExportRows(
      customers: customers,
      fields: fields,
      salesMap: salesMap,
      defaultSalesLabel: defaultSalesLabel,
    );
    return _encodeCsv(rows);
  }

  static Uint8List exportCustomersExcel({
    required List<Customer> customers,
    required List<ExportField> fields,
    required Map<String, String> salesMap,
    String? defaultSalesLabel,
  }) {
    final rows = _buildExportRows(
      customers: customers,
      fields: fields,
      salesMap: salesMap,
      defaultSalesLabel: defaultSalesLabel,
    );
    return _encodeExcel('Customers', rows);
  }

  static List<List<dynamic>> _buildExportRows({
    required List<Customer> customers,
    required List<ExportField> fields,
    required Map<String, String> salesMap,
    String? defaultSalesLabel,
  }) {
    if (fields.isEmpty) {
      throw const FormatException('يرجى اختيار حقل واحد على الأقل للتصدير.');
    }

    final rows = <List<dynamic>>[
      fields.map((f) => f.label).toList(),
    ];

    for (final c in customers) {
      final salesLabel = salesMap[c.salesId] ??
          defaultSalesLabel ??
          AppConstants.msgUnknownEmployee;
      rows.add(
        fields.map((f) => _exportValue(c, f, salesLabel)).toList(),
      );
    }

    return rows;
  }

  static dynamic _exportValue(
    Customer c,
    ExportField field,
    String salesLabel,
  ) {
    switch (field) {
      case ExportField.name:
        return c.name;
      case ExportField.phone:
        return PhoneUtils.toLocalDisplay(c.phone);
      case ExportField.email:
        return c.email ?? '';
      case ExportField.status:
        return AppConstants.statusLabel(c.status);
      case ExportField.price:
        return c.price == c.price.roundToDouble() ? c.price.toInt() : c.price;
      case ExportField.projectName:
        return c.projectName ?? '';
      case ExportField.unitName:
        return c.unitName ?? '';
      case ExportField.leadSource:
        return c.leadSource != null
            ? AppConstants.leadSourceLabel(c.leadSource!)
            : '';
      case ExportField.leadSourceNote:
        return c.leadSourceNote ?? '';
      case ExportField.lostReason:
        return c.lostReason != null
            ? AppConstants.lostReasonLabel(c.lostReason!)
            : '';
      case ExportField.lostReasonNote:
        return c.lostReasonNote ?? '';
      case ExportField.nextFollowUpAt:
        return c.nextFollowUpAt != null
            ? _formatDateTime(c.nextFollowUpAt!.toLocal())
            : '';
      case ExportField.followUpType:
        return c.followUpType != null
            ? AppConstants.followUpTypeLabel(c.followUpType!)
            : '';
      case ExportField.followUpNote:
        return c.followUpNote ?? '';
      case ExportField.notes:
        return c.notes ?? '';
      case ExportField.salesName:
        return salesLabel;
      case ExportField.isArchived:
        return c.isArchived ? 'نعم' : 'لا';
      case ExportField.createdAt:
        return _formatDateTime(c.createdAt.toLocal());
    }
  }

  // ---------------------------------------------------------------------------
  // Encoding & normalization helpers
  // ---------------------------------------------------------------------------

  static Uint8List _encodeCsv(List<List<dynamic>> rows) {
    final csvText = _csvWriter.encode(rows);
    final withBom = csvText.startsWith(utf8Bom) ? csvText : '$utf8Bom$csvText';
    return Uint8List.fromList(utf8.encode(withBom));
  }

  static Uint8List _encodeExcel(String sheetName, List<List<dynamic>> rows) {
    final workbook = xls.Excel.createExcel();
    final defaultSheet = workbook.getDefaultSheet();
    if (defaultSheet != null && defaultSheet != sheetName) {
      workbook.rename(defaultSheet, sheetName);
    }
    final sheet = workbook[sheetName];
    for (final row in rows) {
      sheet.appendRow(
        row.map<xls.CellValue?>((v) {
          if (v == null) return xls.TextCellValue('');
          if (v is int) return xls.IntCellValue(v);
          if (v is double) return xls.DoubleCellValue(v);
          return xls.TextCellValue(v.toString());
        }).toList(),
      );
    }
    final encoded = workbook.encode();
    if (encoded == null) {
      throw const FormatException('تعذر إنشاء ملف Excel.');
    }
    return Uint8List.fromList(encoded);
  }

  static double? _parseImportPrice(Object? raw) {
    if (raw == null) return null;
    if (raw is num) {
      final d = raw.toDouble();
      return d.isFinite ? d : null;
    }
    var text = PhoneUtils.normalizeDigits(raw.toString()).trim();
    if (text.isEmpty) return null;
    text = text
        .replaceAll(',', '')
        .replaceAll('،', '')
        .replaceAll('ج.م', '')
        .replaceAll('EGP', '')
        .replaceAll('egp', '')
        .trim();
    return double.tryParse(text);
  }

  static String _stripBom(String input) {
    var result = input;
    while (result.startsWith(utf8Bom)) {
      result = result.substring(1);
    }
    return result.trim();
  }

  static String _normalizeHeader(String raw) => _normalizeKey(_stripBom(raw));

  static String _normalizeKey(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[_/\-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static String _formatDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }
}

class _ReferenceMatch {
  final String? projectId;
  final String? projectName;
  final String? unitId;
  final String? unitName;
  final String? error;

  const _ReferenceMatch({
    this.projectId,
    this.projectName,
    this.unitId,
    this.unitName,
    this.error,
  });
}
