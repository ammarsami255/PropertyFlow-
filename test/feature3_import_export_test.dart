import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xls;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/core/constants/shared_integration_constants.dart';
import 'package:propertflow/features/auth/data/auth_repository.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/customers/data/customer_import_export_service.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';
import 'package:propertflow/features/customers/presentation/widgets/export_customers_dialog.dart';
import 'package:propertflow/features/customers/presentation/widgets/import_customers_dialog.dart';
import 'package:propertflow/features/dashboard/presentation/admin_dashboard.dart';
import 'package:propertflow/features/dashboard/presentation/sales_dashboard.dart';
import 'package:propertflow/features/notifications/data/notification_repository.dart';
import 'package:propertflow/features/notifications/domain/app_notification_model.dart';
import 'package:propertflow/features/properties/data/property_repository.dart';
import 'package:propertflow/features/properties/data/shared_property_repository.dart';
import 'package:propertflow/features/properties/domain/property_models.dart';
import 'package:propertflow/features/properties/domain/shared_unit_model.dart';

class _FakeCustomerRepository extends Fake implements CustomerRepository {
  final List<Map<String, dynamic>> addedCalls = [];
  final Set<String> existingPhones;
  final Set<String> failingPhones;

  _FakeCustomerRepository({
    Set<String>? existingPhones,
    Set<String>? failingPhones,
  })  : existingPhones = existingPhones ?? <String>{},
        failingPhones = failingPhones ?? <String>{};

  @override
  Future<String> addCustomer({
    required String companyId,
    required String salesId,
    required bool isAdmin,
    required String name,
    required String rawPhone,
    String? email,
    required String status,
    String? projectId,
    String? projectName,
    String? unitId,
    String? unitName,
    required double price,
    String? notes,
    String? leadSource,
    String? leadSourceNote,
    String? lostReason,
    String? lostReasonNote,
    DateTime? nextFollowUpAt,
    String? followUpType,
    String? followUpNote,
    String? actorId,
    String? actorName,
  }) async {
    if (existingPhones.contains(rawPhone)) {
      throw const DuplicatePhoneException(
        'العميل ده متسجل بالفعل عند: أحمد علي',
      );
    }
    if (failingPhones.contains(rawPhone)) {
      throw StateError('network timeout');
    }
    addedCalls.add({
      'companyId': companyId,
      'salesId': salesId,
      'isAdmin': isAdmin,
      'name': name,
      'rawPhone': rawPhone,
      'email': email,
      'status': status,
      'projectId': projectId,
      'projectName': projectName,
      'unitId': unitId,
      'unitName': unitName,
      'price': price,
      'notes': notes,
      'leadSource': leadSource,
      'leadSourceNote': leadSourceNote,
      'lostReason': lostReason,
      'lostReasonNote': lostReasonNote,
      'actorId': actorId,
      'actorName': actorName,
    });
    return 'cust_${addedCalls.length}';
  }
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  final now = DateTime(2026, 6, 15, 10, 30);

  final adminUser = AppUser(
    uid: 'admin_1',
    name: 'المدير العام',
    email: 'admin@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleAdmin,
    isActive: true,
    createdAt: now,
  );

  final sales1 = AppUser(
    uid: 'sales_1',
    name: 'أحمد علي',
    email: 'ahmed@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: true,
    createdAt: now,
  );

  final disabledSales = AppUser(
    uid: 'sales_off',
    name: 'موظف معطل',
    email: 'off@test.com',
    companyId: 'comp_1',
    role: AppConstants.roleSales,
    isActive: false,
    createdAt: now,
  );

  final localProjects = [
    const Project(id: 'proj_1', companyId: 'comp_1', name: 'بالم هيلز'),
  ];

  final localUnits = [
    const Unit(
      id: 'unit_1',
      companyId: 'comp_1',
      projectId: 'proj_1',
      projectName: 'بالم هيلز',
      name: 'A-101',
      price: 5000000,
    ),
  ];

  final sharedUnits = [
    SharedUnitModel(
      id: 'sh_unit_active',
      companyId: 'shared_comp_1',
      normalizedCompanyName: 'test',
      developerName: 'تطوير مصر',
      sourceProjectId: 'src_proj_1',
      sourceUnitId: 'src_unit_1',
      projectName: 'إل مونتي جلالة',
      unitNumber: 'MG-202',
      unitType: 'شاليه',
      area: 120,
      price: 7500000,
      unitDetails: 'إطلالة بحر',
      unitStatus: 'available',
      integrationStatus: SharedIntegrationConstants.statusActive,
      deletedByDeveloper: false,
      createdAt: now,
      updatedAt: now,
    ),
    SharedUnitModel(
      id: 'sh_unit_deleted',
      companyId: 'shared_comp_1',
      normalizedCompanyName: 'test',
      developerName: 'تطوير مصر',
      sourceProjectId: 'src_proj_del',
      sourceUnitId: 'src_unit_del',
      projectName: 'مشروع محذوف',
      unitNumber: 'DEL-99',
      unitType: 'فيلا',
      area: 300,
      price: 15000000,
      unitDetails: '',
      unitStatus: 'unavailable',
      integrationStatus: SharedIntegrationConstants.statusDeletedByDeveloper,
      deletedByDeveloper: true,
      createdAt: now,
      updatedAt: now,
    ),
  ];

  Customer makeCustomer({
    required String id,
    required String name,
    required String phone,
    String salesId = 'sales_1',
    String status = AppConstants.statusFresh,
    double price = 3000000,
    String? projectName = 'بالم هيلز',
    String? unitName = 'A-101',
    bool isArchived = false,
  }) {
    return Customer(
      id: id,
      companyId: 'comp_1',
      name: name,
      phone: phone,
      phoneNormalized: '20${phone.substring(1)}',
      email: '$id@client.com',
      salesId: salesId,
      status: status,
      projectId: 'proj_1',
      projectName: projectName,
      unitId: 'unit_1',
      unitName: unitName,
      price: price,
      notes: 'ملاحظة للعميل $name',
      leadSource: AppConstants.leadSourceFacebook,
      archivedBy: isArchived ? 'admin_1' : null,
      isArchived: isArchived,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('Phone preprocessing for import', () {
    test('normalizes Arabic-Indic & Extended Arabic-Indic digits', () {
      expect(
        CustomerImportExportService.preprocessImportPhone('٠١٠١٢٣٤٥٦٧٨'),
        '201012345678',
      );
      expect(
        CustomerImportExportService.preprocessImportPhone('۰۱۱۲۳۴۵۶۷۸۹'),
        '201123456789',
      );
      expect(
        CustomerImportExportService.preprocessImportPhone('+٢٠ ١٥ ١٢٣٤ ٥٦٧٨'),
        '201512345678',
      );
    });

    test('repairs Excel numeric, .0, and scientific notation phone cells', () {
      expect(
        CustomerImportExportService.preprocessImportPhone(1012345678),
        '201012345678',
      );
      expect(
        CustomerImportExportService.preprocessImportPhone('1012345678'),
        '201012345678',
      );
      expect(
        CustomerImportExportService.preprocessImportPhone('1012345678.0'),
        '201012345678',
      );
      expect(
        CustomerImportExportService.preprocessImportPhone(1012345678.0),
        '201012345678',
      );
      expect(
        CustomerImportExportService.preprocessImportPhone('201012345678.0'),
        '201012345678',
      );
      expect(
        CustomerImportExportService.preprocessImportPhone('1.012345678E9'),
        '201012345678',
      );
      expect(
        CustomerImportExportService.preprocessImportPhone('2.0123456789E11'),
        '201234567890',
      );
      expect(
        CustomerImportExportService.preprocessImportPhone('1312345678'),
        isNull,
      );
      expect(
        CustomerImportExportService.preprocessImportPhone('1012345678.5'),
        isNull,
      );
    });
  });

  group('CSV & Excel encoding / parsing round-trip', () {
    test('Arabic CSV export includes UTF-8 BOM and parses cleanly', () {
      final customers = [
        makeCustomer(id: 'c1', name: 'محمد أحمد', phone: '01011112222'),
      ];
      final bytes = CustomerImportExportService.exportCustomersCsv(
        customers: customers,
        fields: ExportField.values,
        salesMap: {'sales_1': 'أحمد علي'},
      );

      // Verify UTF-8 BOM bytes (0xEF, 0xBB, 0xBF)
      expect(bytes.take(3).toList(), [0xEF, 0xBB, 0xBF]);

      final decodedText = utf8.decode(bytes);
      // Dart's utf8.decode strips leading BOM on VM; raw bytes verified above.
      expect(decodedText.startsWith('الاسم') || decodedText.startsWith('\uFEFFالاسم'), isTrue);

      // Verify internal fields are excluded
      expect(decodedText.contains('companyId'), isFalse);
      expect(decodedText.contains('salesId'), isFalse);
      expect(decodedText.contains('phoneNormalized'), isFalse);
      expect(decodedText.contains('archivedBy'), isFalse);
      expect(decodedText.contains('comp_1'), isFalse);
      expect(decodedText.contains('201011112222'), isFalse);

      // Round-trip parse strips BOM cleanly
      final parsed = CustomerImportExportService.parseCsvBytes(bytes);
      expect(parsed.headers.first, 'الاسم');
      expect(parsed.headers.first.startsWith('\uFEFF'), isFalse);
      expect(parsed.rows.length, 1);
      expect(parsed.rows.first.cells.first, 'محمد أحمد');
      expect(parsed.rows.first.cells[1], '01011112222');
    });

    test('Excel .xlsx template & error report round-trip properly', () {
      final templateBytes = CustomerImportExportService.buildTemplateExcel();
      final parsedTemplate =
          CustomerImportExportService.parseExcelBytes(templateBytes);
      expect(parsedTemplate.headers.length, ImportField.values.length);
      expect(parsedTemplate.rows, isEmpty); // No fake customer rows

      final autoMapped =
          CustomerImportExportService.autoMapColumns(parsedTemplate.headers);
      for (final field in ImportField.values) {
        expect(autoMapped[field], isNotNull,
            reason: 'Field $field should auto-map from template header');
      }

      // Error report Excel & CSV
      const summary = ImportSummary(
        importedCount: 1,
        duplicateRows: [
          ImportErrorRow(
            rowNumber: 3,
            rawName: 'مكرر',
            rawPhone: '01022223333',
            category: ImportErrorCategory.duplicate,
            reason: 'رقم مكرر',
          ),
        ],
        invalidRows: [
          ImportErrorRow(
            rowNumber: 4,
            rawName: 'خاطئ',
            rawPhone: '123',
            category: ImportErrorCategory.invalid,
            reason: 'رقم غير صالح',
          ),
        ],
        failedRows: [],
      );

      final errCsv = CustomerImportExportService.buildErrorReportCsv(summary);
      expect(errCsv.take(3).toList(), [0xEF, 0xBB, 0xBF]);
      final errExcel =
          CustomerImportExportService.buildErrorReportExcel(summary);
      final parsedErr = CustomerImportExportService.parseExcelBytes(errExcel);
      expect(parsedErr.rows.length, 2);
      expect(parsedErr.headers.first, 'رقم الصف');
    });

    test('parses Excel typed cell values (Text, Int, Double, Date)', () {
      final wb = xls.Excel.createExcel();
      final sheet = wb[wb.getDefaultSheet()!];
      sheet.appendRow([
        xls.TextCellValue('client'),
        xls.TextCellValue('phone'),
        xls.TextCellValue('budget'),
        xls.TextCellValue('notes'),
      ]);
      sheet.appendRow([
        xls.TextCellValue('سالم علي'),
        xls.DoubleCellValue(1012345678.0),
        xls.IntCellValue(4500000),
        xls.DateCellValue(year: 2026, month: 5, day: 20),
      ]);
      final bytes = Uint8List.fromList(wb.encode()!);

      final parsed = CustomerImportExportService.parseExcelBytes(bytes);
      expect(parsed.rows.length, 1);
      final mapping =
          CustomerImportExportService.autoMapColumns(parsed.headers);
      expect(mapping[ImportField.name], 0);
      expect(mapping[ImportField.phone], 1);
      expect(mapping[ImportField.price], 2);
      expect(mapping[ImportField.notes], 3);

      final validation = CustomerImportExportService.validateRows(
        table: parsed,
        columnMapping: mapping,
        companyId: 'comp_1',
        defaultSalesId: 'sales_1',
        availableAssignees: [adminUser, sales1],
        localProjects: localProjects,
        localUnits: localUnits,
        sharedUnits: sharedUnits,
      );
      expect(validation.validRows.length, 1);
      expect(validation.validRows.first.phoneNormalized, '201012345678');
      expect(validation.validRows.first.phoneForStorage, '01012345678');
      expect(validation.validRows.first.notes, '2026-05-20');
    });
  });

  group('Column mapping, validation & reference matching', () {
    test('supports manual remap and validates local, active shared, missing, deleted shared', () {
      const table = ParsedImportTable(
        headers: ['colA', 'colB', 'colC', 'colD', 'colE', 'colF', 'colG'],
        rows: [
          // Valid local project/unit
          ParsedImportRow(rowNumber: 2, cells: [
            'عميل محلي',
            '01010000001',
            '3500000',
            'بالم هيلز',
            'A-101',
            'جديد',
            '',
          ]),
          // Valid active shared unit
          ParsedImportRow(rowNumber: 3, cells: [
            'عميل مشترك',
            '1.010000002E9',
            '7500000',
            'إل مونتي جلالة',
            'MG-202',
            'مهتم',
            '',
          ]),
          // Invalid: missing project
          ParsedImportRow(rowNumber: 4, cells: [
            'عميل مشروع مفقود',
            '01010000003',
            '1000000',
            'مشروع غير موجود',
            '',
            'جديد',
            '',
          ]),
          // Invalid: deleted shared unit
          ParsedImportRow(rowNumber: 5, cells: [
            'عميل وحدة محذوفة',
            '01010000004',
            '15000000',
            'مشروع محذوف',
            'DEL-99',
            'جديد',
            '',
          ]),
          // Invalid: lost without lostReason
          ParsedImportRow(rowNumber: 6, cells: [
            'عميل خسارة ناقص',
            '01010000005',
            '2000000',
            '',
            '',
            'خسارة',
            '',
          ]),
          // Valid: lost with Arabic lostReason
          ParsedImportRow(rowNumber: 7, cells: [
            'عميل خسارة صحيح',
            '01010000006',
            '2000000',
            '',
            '',
            'خسارة',
            'السعر مرتفع',
          ]),
        ],
      );

      final manualMap = {
        for (final f in ImportField.values) f: null,
        ImportField.name: 0,
        ImportField.phone: 1,
        ImportField.price: 2,
        ImportField.project: 3,
        ImportField.unit: 4,
        ImportField.status: 5,
        ImportField.lostReason: 6,
      };

      final result = CustomerImportExportService.validateRows(
        table: table,
        columnMapping: manualMap,
        companyId: 'comp_1',
        defaultSalesId: 'sales_1',
        availableAssignees: [adminUser, sales1, disabledSales],
        localProjects: localProjects,
        localUnits: localUnits,
        sharedUnits: sharedUnits,
      );

      expect(result.validRows.length, 3);
      expect(result.validRows[0].projectId, 'proj_1');
      expect(result.validRows[0].unitId, 'unit_1');
      expect(result.validRows[1].projectId, 'src_proj_1');
      expect(result.validRows[1].unitId, 'src_unit_1');
      expect(result.validRows[1].unitName, 'تطوير مصر - MG-202 (شاليه)');
      expect(result.validRows[2].lostReason, AppConstants.lostReasonPriceTooHigh);

      expect(result.invalidRows.length, 3);
      expect(result.invalidRows[0].rowNumber, 4);
      expect(result.invalidRows[1].rowNumber, 5);
      expect(result.invalidRows[1].reason.contains('محذوفة'), isTrue);
      expect(result.invalidRows[2].rowNumber, 6);
    });

    test('shared-unit export->re-import round-trip preserves sourceUnitId and formatted unitName', () {
      const formattedUnitName = 'تطوير مصر - MG-202 (شاليه)';
      final exportedCustomer = Customer(
        id: 'c_shared',
        companyId: 'comp_1',
        name: 'سعيد علي',
        phone: '01099990000',
        phoneNormalized: '201099990000',
        salesId: 'sales_1',
        status: AppConstants.statusInterested,
        projectId: 'src_proj_1',
        projectName: 'إل مونتي جلالة',
        unitId: 'src_unit_1',
        unitName: formattedUnitName,
        price: 7500000,
        createdAt: now,
        updatedAt: now,
      );

      final csvBytes = CustomerImportExportService.exportCustomersCsv(
        customers: [exportedCustomer],
        fields: [
          ExportField.name,
          ExportField.phone,
          ExportField.price,
          ExportField.projectName,
          ExportField.unitName,
          ExportField.status,
        ],
        salesMap: {'sales_1': 'أحمد علي'},
      );
      final parsedCsv = CustomerImportExportService.parseCsvBytes(csvBytes);
      final validation = CustomerImportExportService.validateRows(
        table: parsedCsv,
        columnMapping: CustomerImportExportService.autoMapColumns(parsedCsv.headers),
        companyId: 'comp_1',
        defaultSalesId: 'sales_1',
        availableAssignees: [adminUser, sales1],
        localProjects: localProjects,
        localUnits: localUnits,
        sharedUnits: sharedUnits,
      );

      expect(validation.invalidRows, isEmpty);
      expect(validation.validRows.length, 1);
      expect(validation.validRows.first.projectId, 'src_proj_1');
      expect(validation.validRows.first.unitId, 'src_unit_1');
      expect(validation.validRows.first.unitName, formattedUnitName);

      final xlsxBytes = CustomerImportExportService.exportCustomersExcel(
        customers: [exportedCustomer],
        fields: [
          ExportField.name,
          ExportField.phone,
          ExportField.price,
          ExportField.projectName,
          ExportField.unitName,
        ],
        salesMap: {'sales_1': 'أحمد علي'},
      );
      final parsedXlsx = CustomerImportExportService.parseExcelBytes(xlsxBytes);
      final xlsxValidation = CustomerImportExportService.validateRows(
        table: parsedXlsx,
        columnMapping: CustomerImportExportService.autoMapColumns(parsedXlsx.headers),
        companyId: 'comp_1',
        defaultSalesId: 'sales_1',
        availableAssignees: [adminUser, sales1],
        localProjects: localProjects,
        localUnits: localUnits,
        sharedUnits: sharedUnits,
      );
      expect(xlsxValidation.invalidRows, isEmpty);
      expect(xlsxValidation.validRows.first.unitId, 'src_unit_1');
      expect(xlsxValidation.validRows.first.unitName, formattedUnitName);
    });

    test('reports explicit ambiguity error when unit matches multiple active projects without project name', () {
      final ambiguousSharedUnits = [
        ...sharedUnits,
        SharedUnitModel(
          id: 'sh_unit_dup_num',
          companyId: 'shared_comp_1',
          normalizedCompanyName: 'test',
          developerName: 'إعمار',
          sourceProjectId: 'src_proj_2',
          sourceUnitId: 'src_unit_2',
          projectName: 'مراسي',
          unitNumber: 'A-101', // same unit number as local unit in بالم هيلز
          unitType: 'فيلا',
          area: 250,
          price: 12000000,
          unitDetails: '',
          unitStatus: 'available',
          integrationStatus: SharedIntegrationConstants.statusActive,
          deletedByDeveloper: false,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      const table = ParsedImportTable(
        headers: ['الاسم', 'الهاتف', 'السعر', 'المشروع', 'الوحدة'],
        rows: [
          ParsedImportRow(
            rowNumber: 2,
            cells: ['عميل غامض', '01012340000', '5000000', '', 'A-101'],
          ),
          ParsedImportRow(
            rowNumber: 3,
            cells: ['عميل محدد', '01012340001', '12000000', 'مراسي', 'A-101'],
          ),
        ],
      );

      final result = CustomerImportExportService.validateRows(
        table: table,
        columnMapping: CustomerImportExportService.autoMapColumns(table.headers),
        companyId: 'comp_1',
        defaultSalesId: 'sales_1',
        availableAssignees: [adminUser, sales1],
        localProjects: localProjects,
        localUnits: localUnits,
        sharedUnits: ambiguousSharedUnits,
      );

      expect(result.invalidRows.length, 1);
      expect(result.invalidRows.first.rowNumber, 2);
      expect(
        result.invalidRows.first.reason,
        'رقم الوحدة مطابق لأكثر من مشروع، يرجى تحديد اسم المشروع',
      );
      expect(result.validRows.length, 1);
      expect(result.validRows.first.rowNumber, 3);
      expect(result.validRows.first.unitId, 'src_unit_2');
      expect(result.validRows.first.unitName, 'إعمار - A-101 (فيلا)');
    });

    test('detects in-file duplicates, repo duplicates, and failed rows without stopping', () async {
      const table = ParsedImportTable(
        headers: ['الاسم', 'الهاتف', 'السعر'],
        rows: [
          ParsedImportRow(rowNumber: 2, cells: ['صف سليم 1', '01011111111', '1000']),
          ParsedImportRow(rowNumber: 3, cells: ['مكرر بالملف', '٠١٠١١١١١١١١', '2000']),
          ParsedImportRow(rowNumber: 4, cells: ['مكرر بالنظام', '01022222222', '3000']),
          ParsedImportRow(rowNumber: 5, cells: ['فشل شبكة', '01033333333', '4000']),
          ParsedImportRow(rowNumber: 6, cells: ['صف سليم 2', '1044444444', '5000']),
        ],
      );

      final validation = CustomerImportExportService.validateRows(
        table: table,
        columnMapping: CustomerImportExportService.autoMapColumns(table.headers),
        companyId: 'comp_1',
        defaultSalesId: 'sales_1',
        availableAssignees: [adminUser, sales1],
        localProjects: localProjects,
        localUnits: localUnits,
      );

      expect(validation.validRows.length, 4);
      expect(validation.duplicateRows.length, 1);
      expect(validation.duplicateRows.first.rowNumber, 3);

      final fakeRepo = _FakeCustomerRepository(
        existingPhones: {'01022222222'},
        failingPhones: {'01033333333'},
      );
      final progressTicks = <String>[];

      final summary = await CustomerImportExportService.executeImport(
        actor: adminUser,
        validation: validation,
        repository: fakeRepo,
        onProgress: (done, total) => progressTicks.add('$done/$total'),
      );

      expect(summary.importedCount, 2);
      expect(summary.duplicateRows.length, 2); // 1 in-file + 1 repo
      expect(summary.failedRows.length, 1);
      expect(summary.failedRows.first.rowNumber, 5);
      expect(fakeRepo.addedCalls.length, 2);
      expect(fakeRepo.addedCalls.first['actorId'], adminUser.uid);
      expect(fakeRepo.addedCalls.last['rawPhone'], '01044444444');
      expect(progressTicks.last, '4/4');
    });

    test('executeImport rejects non-admin actor', () async {
      const validation = ImportValidationResult(
        validRows: [],
        duplicateRows: [],
        invalidRows: [],
      );
      expect(
        () => CustomerImportExportService.executeImport(
          actor: sales1,
          validation: validation,
          repository: _FakeCustomerRepository(),
        ),
        throwsFormatException,
      );
    });
  });

  group('Export filtering & privacy', () {
    test('exports only the exact filtered list without internal fields', () {
      final filteredOnly = [
        makeCustomer(id: 'c_match', name: 'عميل مطابق', phone: '01299998888'),
      ];
      final bytes = CustomerImportExportService.exportCustomersCsv(
        customers: filteredOnly,
        fields: [ExportField.name, ExportField.phone, ExportField.salesName],
        salesMap: {'sales_1': 'أحمد علي'},
      );
      final text = utf8.decode(bytes);
      expect(text.contains('عميل مطابق'), isTrue);
      expect(text.contains('01299998888'), isTrue);
      expect(text.contains('أحمد علي'), isTrue);
      expect(text.contains('comp_1'), isFalse);
      expect(text.contains('sales_1'), isFalse);
      expect(text.contains('c_match'), isFalse);
    });
  });

  group('Widget tests (RBAC & responsive layouts)', () {
    final sampleCustomers = [
      makeCustomer(id: 'c1', name: 'أحمد محمد', phone: '01012345678'),
    ];

    testWidgets('Admin dashboard shows both Import and Export buttons', (tester) async {
      _setViewport(tester, const Size(1280, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminCustomersProvider.overrideWith((ref) => Stream.value(sampleCustomers)),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1])),
            projectsProvider.overrideWith((ref) => Stream.value(localProjects)),
            allUnitsProvider.overrideWith((ref) => Stream.value(localUnits)),
            sharedUnitsStreamProvider.overrideWith((ref) => Stream.value(sharedUnits)),
            customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
            rawNotificationsProvider.overrideWith((ref) => Stream.value(const <AppNotification>[])),
          ],
          child: const MaterialApp(home: AdminDashboard()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('استيراد'), findsOneWidget);
      expect(find.text('تصدير'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Sales dashboard shows Export ONLY (no Import)', (tester) async {
      _setViewport(tester, const Size(375, 812));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(sales1)),
            salesCustomersProvider.overrideWith((ref) => Stream.value(sampleCustomers)),
            rawNotificationsProvider.overrideWith((ref) => Stream.value(const <AppNotification>[])),
          ],
          child: const MaterialApp(home: SalesDashboard()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تصدير'), findsOneWidget);
      expect(find.text('استيراد'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ExportCustomersDialog renders cleanly at 375x812 and 1280x900', (tester) async {
      for (final size in const [Size(375, 812), Size(1280, 900)]) {
        _setViewport(tester, size);
        String? savedName;
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('export_${size.width}'),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => showDialog(
                    context: ctx,
                    builder: (_) => ExportCustomersDialog(
                      customers: sampleCustomers,
                      salesMap: const {'sales_1': 'أحمد علي'},
                      onSaveFile: ({
                        required bytes,
                        required fileName,
                        required mimeType,
                      }) async {
                        savedName = fileName;
                        return true;
                      },
                    ),
                  ),
                  child: const Text('open_export'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open_export'));
        await tester.pumpAndSettle();
        expect(find.text('تصدير العملاء'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('تصدير Excel'));
        await tester.pumpAndSettle();
        expect(savedName, endsWith('.xlsx'));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('ImportCustomersDialog renders multi-step flow at 375x812 and 1280x900', (tester) async {
      final csvBytes = Uint8List.fromList(
        utf8.encode('\uFEFFالاسم,رقم الهاتف,السعر\r\nعميل جديد,01055556666,2000000\r\n'),
      );

      for (final size in const [Size(375, 812), Size(1280, 900)]) {
        _setViewport(tester, size);
        final fakeRepo = _FakeCustomerRepository();
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey('import_${size.width}'),
            overrides: [
              currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
              adminSalesListProvider.overrideWith((ref) => Stream.value([sales1])),
              projectsProvider.overrideWith((ref) => Stream.value(localProjects)),
              allUnitsProvider.overrideWith((ref) => Stream.value(localUnits)),
              sharedUnitsStreamProvider.overrideWith((ref) => Stream.value(sharedUnits)),
              customerRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: ImportCustomersDialog(
                  onPickFile: () async => PickedImportFile(
                    name: 'leads.csv',
                    bytes: csvBytes,
                  ),
                  onSaveFile: ({
                    required bytes,
                    required fileName,
                    required mimeType,
                  }) async =>
                      true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('استيراد العملاء (CSV / Excel)'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('اختيار ملف CSV أو Excel'));
        await tester.pumpAndSettle();
        expect(find.text('مطابقة الأعمدة ومعاينة البيانات'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('بدء الاستيراد (1)'));
        await tester.pumpAndSettle();
        expect(find.text('ملخص عملية الاستيراد'), findsOneWidget);
        expect(fakeRepo.addedCalls.length, 1);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('ImportCustomersDialog exposes error report download on 0 valid rows', (tester) async {
      _setViewport(tester, const Size(375, 812));
      final invalidCsvBytes = Uint8List.fromList(
        utf8.encode('\uFEFFالاسم,رقم الهاتف,السعر\r\nخاطئ,123,abc\r\n'),
      );
      String? savedName;

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('import_zero_valid'),
          overrides: [
            currentUserProfileProvider.overrideWith((ref) => Stream.value(adminUser)),
            adminSalesListProvider.overrideWith((ref) => Stream.value([sales1])),
            projectsProvider.overrideWith((ref) => Stream.value(localProjects)),
            allUnitsProvider.overrideWith((ref) => Stream.value(localUnits)),
            sharedUnitsStreamProvider.overrideWith((ref) => Stream.value(sharedUnits)),
            customerRepositoryProvider.overrideWithValue(_FakeCustomerRepository()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ImportCustomersDialog(
                onPickFile: () async => PickedImportFile(
                  name: 'bad.csv',
                  bytes: invalidCsvBytes,
                ),
                onSaveFile: ({
                  required bytes,
                  required fileName,
                  required mimeType,
                }) async {
                  savedName = fileName;
                  return true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('اختيار ملف CSV أو Excel'));
      await tester.pumpAndSettle();

      expect(find.text('تحميل تقرير الأخطاء CSV'), findsOneWidget);
      expect(find.text('تحميل تقرير الأخطاء Excel'), findsOneWidget);
      await tester.tap(find.text('تحميل تقرير الأخطاء CSV'));
      await tester.pumpAndSettle();
      expect(savedName, endsWith('.csv'));
      expect(tester.takeException(), isNull);
    });
  });
}
