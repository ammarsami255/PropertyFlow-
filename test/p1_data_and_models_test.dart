import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/customers/data/customer_repository.dart';
import 'package:propertflow/features/customers/domain/customer_activity_model.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';

void main() {
  group('AppConstants P1 Enums & Helpers', () {
    test('maxBulkReassignBatchSize stays under Firestore 20-lookup rule cap', () {
      expect(AppConstants.maxBulkReassignBatchSize, 8);
      // Worst-case: 2 cached user reads + 2 * 8 getAfter reads = 18 <= 20
      expect(2 + 2 * AppConstants.maxBulkReassignBatchSize, lessThanOrEqualTo(20));
    });

    test('All follow-up types have non-empty Arabic labels, colors, icons', () {
      expect(AppConstants.allFollowUpTypes.length, 4);
      for (final type in AppConstants.allFollowUpTypes) {
        final label = AppConstants.followUpTypeLabel(type);
        expect(label, isNotEmpty);
        expect(label, isNot(equals(type)));
        expect(AppConstants.followUpTypeColor(type), isNotNull);
        expect(AppConstants.followUpTypeIcon(type), isNotNull);
      }
      expect(AppConstants.followUpTypeLabel('unknown_type'), 'unknown_type');
    });

    test('All activity types & manual subset are configured properly', () {
      expect(AppConstants.allActivityTypes.length, 18);
      expect(AppConstants.manualActivityTypes.length, 5);
      for (final manual in AppConstants.manualActivityTypes) {
        expect(AppConstants.allActivityTypes, contains(manual));
      }
      expect(
        AppConstants.manualActivityTypes,
        isNot(contains(AppConstants.activityReassigned)),
      );
      expect(
        AppConstants.manualActivityTypes,
        isNot(contains(AppConstants.activityCustomerEdited)),
      );
      expect(
        AppConstants.manualActivityTypes,
        isNot(contains(AppConstants.activityArchived)),
      );
      expect(
        AppConstants.manualActivityTypes,
        isNot(contains(AppConstants.activityRestored)),
      );
      for (final type in AppConstants.allActivityTypes) {
        final label = AppConstants.activityTypeLabel(type);
        expect(label, isNotEmpty);
        expect(label, isNot(equals(type)));
        expect(AppConstants.activityTypeColor(type), isNotNull);
        expect(AppConstants.activityTypeIcon(type), isNotNull);
      }
    });

    test('All lead sources have Arabic labels, colors, and icons', () {
      expect(AppConstants.allLeadSources.length, 8);
      for (final source in AppConstants.allLeadSources) {
        final label = AppConstants.leadSourceLabel(source);
        expect(label, isNotEmpty);
        expect(label, isNot(equals(source)));
        expect(AppConstants.leadSourceColor(source), isNotNull);
        expect(AppConstants.leadSourceIcon(source), isNotNull);
      }
    });

    test('All lost reasons have Arabic labels, colors, and icons', () {
      expect(AppConstants.allLostReasons.length, 7);
      for (final reason in AppConstants.allLostReasons) {
        final label = AppConstants.lostReasonLabel(reason);
        expect(label, isNotEmpty);
        expect(label, isNot(equals(reason)));
        expect(AppConstants.lostReasonColor(reason), isNotNull);
        expect(AppConstants.lostReasonIcon(reason), isNotNull);
      }
    });
  });

  group('AppUser Fail-Closed Parsing ([SEC-14])', () {
    test('Missing or malformed isActive defaults to false and role defaults to empty', () {
      final missing = AppUser.fromMap('u1', {});
      expect(missing.isActive, isFalse);
      expect(missing.role, '');
      expect(missing.isAdmin, isFalse);
      expect(missing.isSales, isFalse);
      expect(missing.createdAt, DateTime.fromMillisecondsSinceEpoch(0));

      final malformed = AppUser.fromMap('u2', {
        'name': 123,
        'email': false,
        'companyId': ['bad'],
        'role': 999,
        'isActive': 'true',
        'createdAt': '2026-01-01',
      });
      expect(malformed.name, '');
      expect(malformed.email, '');
      expect(malformed.companyId, '');
      expect(malformed.role, '');
      expect(malformed.isActive, isFalse);
    });

    test('Valid AppUser parses cleanly', () {
      final ts = DateTime(2026, 9, 14, 10, 30);
      final user = AppUser.fromMap('u_admin', {
        'name': 'سارة علي',
        'email': 'sara@company.com',
        'companyId': 'comp_1',
        'role': AppConstants.roleAdmin,
        'isActive': true,
        'createdAt': Timestamp.fromDate(ts),
      });
      expect(user.isActive, isTrue);
      expect(user.isAdmin, isTrue);
      expect(user.name, 'سارة علي');
      expect(user.createdAt, ts);
    });
  });

  group('Customer Safe Parsing, Serialization & copyWith Clear Flags', () {
    final baseTime = DateTime(2026, 10, 1, 9, 0);

    test('fromMap survives malformed legacy data without throwing ([SEC-14])', () {
      final c = Customer.fromMap('c_bad', {
        'companyId': 42,
        'name': null,
        'phone': true,
        'phoneNormalized': {},
        'salesId': [],
        'status': 'invalid_status',
        'price': 'not_a_number',
        'leadSource': 'tiktok_unknown',
        'lostReason': 'bad_reason',
        'followUpType': 'carrier_pigeon',
        'nextFollowUpAt': 'tomorrow',
        'notes': 12345,
        'createdAt': 'bad_ts',
        'updatedAt': 999,
      });

      expect(c.companyId, '');
      expect(c.name, '');
      expect(c.phone, '');
      expect(c.status, AppConstants.statusFresh);
      expect(c.price, 0.0);
      expect(c.leadSource, isNull);
      expect(c.lostReason, isNull);
      expect(c.followUpType, isNull);
      expect(c.nextFollowUpAt, isNull);
      expect(c.notes, isNull);
      expect(c.createdAt, DateTime.fromMillisecondsSinceEpoch(0));
      expect(c.updatedAt, DateTime.fromMillisecondsSinceEpoch(0));
    });

    test('fromMap parses numeric strings safely and rejects negative/non-finite prices', () {
      expect(Customer.fromMap('c1', {'price': '2,500,000'}).price, 2500000.0);
      expect(Customer.fromMap('c2', {'price': -500}).price, 0.0);
      expect(Customer.fromMap('c3', {'price': double.infinity}).price, 0.0);
      expect(Customer.fromMap('c4', {'price': double.nan}).price, 0.0);
    });

    test('toMap includes P1 fields only when non-null/non-empty and excludes salesName', () {
      final minimal = Customer(
        id: 'c_min',
        companyId: 'comp_1',
        name: 'أحمد',
        phone: '01012345678',
        phoneNormalized: '201012345678',
        salesId: 'sales_1',
        status: AppConstants.statusFresh,
        price: 1000000,
        leadSource: '',
        lostReasonNote: '',
        followUpNote: '',
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      final minMap = minimal.toMap();
      expect(minMap.containsKey('salesName'), isFalse);
      expect(minMap.containsKey('leadSource'), isFalse);
      expect(minMap.containsKey('lostReason'), isFalse);
      expect(minMap.containsKey('lostReasonNote'), isFalse);
      expect(minMap.containsKey('nextFollowUpAt'), isFalse);
      expect(minMap.containsKey('followUpType'), isFalse);
      expect(minMap.containsKey('followUpNote'), isFalse);

      final full = Customer(
        id: 'c_full',
        companyId: 'comp_1',
        name: 'محمد',
        phone: '01012345678',
        phoneNormalized: '201012345678',
        salesId: 'sales_1',
        status: AppConstants.statusLost,
        price: 3500000,
        notes: 'تفاصيل',
        leadSource: AppConstants.leadSourceFacebook,
        leadSourceNote: 'حملة أكتوبر',
        lostReason: AppConstants.lostReasonPriceTooHigh,
        lostReasonNote: 'الميزانية أقل',
        nextFollowUpAt: baseTime.add(const Duration(days: 2)),
        followUpType: AppConstants.followUpCall,
        followUpNote: 'عرض خطة سداد بديلة',
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      final fullMap = full.toMap();
      expect(fullMap['leadSource'], AppConstants.leadSourceFacebook);
      expect(fullMap['leadSourceNote'], 'حملة أكتوبر');
      expect(fullMap['lostReason'], AppConstants.lostReasonPriceTooHigh);
      expect(fullMap['lostReasonNote'], 'الميزانية أقل');
      expect(fullMap['followUpType'], AppConstants.followUpCall);
      expect(fullMap['followUpNote'], 'عرض خطة سداد بديلة');
      expect(fullMap['nextFollowUpAt'], isA<Timestamp>());
      expect(fullMap.containsKey('salesName'), isFalse);
    });

    test('copyWith clear flags reset nullable P1 fields to null ([SEC-15])', () {
      final customer = Customer(
        id: 'c_1',
        companyId: 'comp_1',
        name: 'خالد',
        phone: '01012345678',
        phoneNormalized: '201012345678',
        salesId: 'sales_1',
        status: AppConstants.statusLost,
        price: 2000000,
        notes: 'ملاحظة قديمة',
        leadSource: AppConstants.leadSourceAqarmap,
        leadSourceNote: 'إعلان ممول',
        lostReason: AppConstants.lostReasonLocation,
        lostReasonNote: 'بعيد عن العمل',
        nextFollowUpAt: baseTime,
        followUpType: AppConstants.followUpSiteVisit,
        followUpNote: 'زيارة الساعة 3',
        createdAt: baseTime,
        updatedAt: baseTime,
      );

      final cleared = customer.copyWith(
        status: AppConstants.statusFollowUp,
        clearNotes: true,
        clearLeadSource: true,
        clearLostReason: true,
        clearFollowUp: true,
      );

      expect(cleared.status, AppConstants.statusFollowUp);
      expect(cleared.notes, isNull);
      expect(cleared.leadSource, isNull);
      expect(cleared.leadSourceNote, isNull);
      expect(cleared.lostReason, isNull);
      expect(cleared.lostReasonNote, isNull);
      expect(cleared.nextFollowUpAt, isNull);
      expect(cleared.followUpType, isNull);
      expect(cleared.followUpNote, isNull);
      expect(cleared.hasFollowUp, isFalse);
    });
  });

  group('Customer Follow-Up Date Helpers', () {
    final now = DateTime(2026, 10, 15, 14, 0);

    Customer withFollowUp(DateTime? due) => Customer(
          id: 'c_fu',
          companyId: 'comp_1',
          name: 'عميل',
          phone: '01012345678',
          phoneNormalized: '201012345678',
          salesId: 'sales_1',
          status: AppConstants.statusFollowUp,
          price: 1000000,
          nextFollowUpAt: due,
          followUpType: due != null ? AppConstants.followUpCall : null,
          createdAt: now,
          updatedAt: now,
        );

    test('No follow-up returns false for all buckets', () {
      final c = withFollowUp(null);
      expect(c.hasFollowUp, isFalse);
      expect(c.isFollowUpOverdueAt(now), isFalse);
      expect(c.isFollowUpDueTodayAt(now), isFalse);
      expect(c.isFollowUpUpcomingAt(now), isFalse);
    });

    test('Overdue, due-today, and upcoming partition strictly and exhaustively', () {
      final overdue = withFollowUp(DateTime(2026, 10, 15, 13, 59, 59));
      expect(overdue.hasFollowUp, isTrue);
      expect(overdue.isFollowUpOverdueAt(now), isTrue);
      expect(overdue.isFollowUpDueTodayAt(now), isFalse);
      expect(overdue.isFollowUpUpcomingAt(now), isFalse);

      final dueNow = withFollowUp(DateTime(2026, 10, 15, 14, 0));
      expect(dueNow.isFollowUpOverdueAt(now), isFalse);
      expect(dueNow.isFollowUpDueTodayAt(now), isTrue);
      expect(dueNow.isFollowUpUpcomingAt(now), isFalse);

      final lateToday = withFollowUp(DateTime(2026, 10, 15, 23, 59, 59));
      expect(lateToday.isFollowUpOverdueAt(now), isFalse);
      expect(lateToday.isFollowUpDueTodayAt(now), isTrue);
      expect(lateToday.isFollowUpUpcomingAt(now), isFalse);

      final midnightTomorrow = withFollowUp(DateTime(2026, 10, 16, 0, 0));
      expect(midnightTomorrow.isFollowUpOverdueAt(now), isFalse);
      expect(midnightTomorrow.isFollowUpDueTodayAt(now), isFalse);
      expect(midnightTomorrow.isFollowUpUpcomingAt(now), isTrue);
    });
  });

  group('CustomerActivity Model ([SEC-05], [SEC-12])', () {
    test('Uses exact flat scalar keys and serverTimestamp on toCreateMap', () {
      final now = DateTime(2026, 10, 15, 12, 0);
      final activity = CustomerActivity(
        id: 'act_1',
        companyId: 'comp_1',
        customerId: 'cust_1',
        type: AppConstants.activityStatusChange,
        actorId: 'u_1',
        actorName: 'أحمد',
        summary: 'تم تغيير الحالة',
        oldValue: 'جديد',
        newValue: 'مهتم',
        createdAt: now,
      );

      final createMap = activity.toCreateMap();
      expect(createMap.keys.toSet(), {
        'companyId',
        'customerId',
        'type',
        'actorId',
        'actorName',
        'summary',
        'oldValue',
        'newValue',
        'createdAt',
      });
      expect(createMap.containsKey('id'), isFalse);
      expect(createMap.containsKey('metadata'), isFalse);
      expect(createMap['createdAt'], isA<FieldValue>());

      final plainMap = activity.toMap();
      expect(plainMap['createdAt'], isA<Timestamp>());
    });

    test('Omits empty/null oldValue and newValue and safely parses malformed data', () {
      final act = CustomerActivity(
        id: 'act_2',
        companyId: 'comp_1',
        customerId: 'cust_1',
        type: AppConstants.activityNote,
        actorId: 'u_1',
        actorName: 'أحمد',
        summary: 'ملاحظة جديدة',
        oldValue: '',
        newValue: null,
        createdAt: DateTime(2026, 10, 15),
      );
      final createMap = act.toCreateMap();
      expect(createMap.containsKey('oldValue'), isFalse);
      expect(createMap.containsKey('newValue'), isFalse);

      final malformed = CustomerActivity.fromMap('act_bad', {
        'type': 'invalid_type',
        'summary': 123,
        'oldValue': true,
        'newValue': {},
        'createdAt': 'not_a_timestamp',
      });
      expect(malformed.type, AppConstants.activityNote);
      expect(malformed.summary, '');
      expect(malformed.oldValue, isNull);
      expect(malformed.newValue, isNull);
      expect(malformed.createdAt, DateTime.fromMillisecondsSinceEpoch(0));
    });
  });

  group('CustomerRepository Pure Helpers & BulkReassignResult', () {
    final now = DateTime(2026, 10, 15, 10, 0);

    test('buildSafeUpdateMap excludes immutable/follow-up fields and deletes cleared fields', () {
      final original = Customer(
        id: 'cust_1',
        companyId: 'comp_1',
        name: 'عميل',
        phone: '01012345678',
        phoneNormalized: '201012345678',
        salesId: 'sales_old',
        status: AppConstants.statusLost,
        price: 2000000,
        notes: 'قديم',
        leadSource: AppConstants.leadSourceFacebook,
        leadSourceNote: 'حملة قديمة',
        lostReason: AppConstants.lostReasonPriceTooHigh,
        lostReasonNote: 'غالي',
        nextFollowUpAt: now.add(const Duration(days: 1)),
        followUpType: AppConstants.followUpCall,
        createdAt: now,
        updatedAt: now,
      );

      final reopened = original.copyWith(
        status: AppConstants.statusFollowUp,
        salesId: 'sales_should_never_be_written',
        clearNotes: true,
        clearLeadSource: true,
        clearLostReason: true,
      );

      final map = CustomerRepository.buildSafeUpdateMap(
        updated: reopened,
        baseline: original,
      );

      // Immutable & follow-up keys MUST NEVER appear
      expect(map.containsKey('companyId'), isFalse);
      expect(map.containsKey('phone'), isFalse);
      expect(map.containsKey('phoneNormalized'), isFalse);
      expect(map.containsKey('salesId'), isFalse);
      expect(map.containsKey('createdAt'), isFalse);
      expect(map.containsKey('nextFollowUpAt'), isFalse);
      expect(map.containsKey('followUpType'), isFalse);
      expect(map.containsKey('followUpNote'), isFalse);

      expect(map['updatedAt'], isA<FieldValue>());
      expect(map['status'], AppConstants.statusFollowUp);
      expect(map['notes'], isA<FieldValue>());
      expect(map['leadSource'], isA<FieldValue>());
      expect(map['leadSourceNote'], isA<FieldValue>());
      expect(map['lostReason'], isA<FieldValue>());
      expect(map['lostReasonNote'], isA<FieldValue>());
      // Price unchanged relative to baseline
      expect(map.containsKey('price'), isFalse);
    });

    test('buildSafeUpdateMap requires lostReason when transitioning to lost', () {
      final fresh = Customer(
        id: 'cust_2',
        companyId: 'comp_1',
        name: 'عميل',
        phone: '01012345678',
        phoneNormalized: '201012345678',
        salesId: 'sales_1',
        status: AppConstants.statusFresh,
        price: 1000000,
        createdAt: now,
        updatedAt: now,
      );

      expect(
        () => CustomerRepository.buildSafeUpdateMap(
          updated: fresh.copyWith(status: AppConstants.statusLost),
          baseline: fresh,
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('buildSafeUpdateMap allows untouched legacy lost customer lacking lostReason', () {
      final legacyLost = Customer(
        id: 'cust_legacy',
        companyId: 'comp_1',
        name: 'عميل قديم',
        phone: '01012345678',
        phoneNormalized: '201012345678',
        salesId: 'sales_1',
        status: AppConstants.statusLost,
        price: 1000000,
        createdAt: now,
        updatedAt: now,
      );

      final map = CustomerRepository.buildSafeUpdateMap(
        updated: legacyLost.copyWith(notes: 'ملاحظة'),
        baseline: legacyLost,
      );
      expect(map['notes'], 'ملاحظة');
      expect(map.containsKey('lostReason'), isFalse);
    });

    test('resolveRegistryPhone falls back from phoneNormalized to phone and rejects invalid', () {
      Customer make(String norm, String raw) => Customer(
            id: 'c',
            companyId: 'comp',
            name: 'n',
            phone: raw,
            phoneNormalized: norm,
            salesId: 's',
            status: AppConstants.statusFresh,
            price: 0,
            createdAt: now,
            updatedAt: now,
          );

      expect(
        CustomerRepository.resolveRegistryPhone(make('201012345678', '010')),
        '201012345678',
      );
      expect(
        CustomerRepository.resolveRegistryPhone(make('', '+20 11 1234 5678')),
        '201112345678',
      );
      expect(
        CustomerRepository.resolveRegistryPhone(make('', '123')),
        isNull,
      );
    });

    test('chunkList respects maxBulkReassignBatchSize (8)', () {
      final items = List.generate(18, (i) => i);
      final chunks = CustomerRepository.chunkList(
        items,
        AppConstants.maxBulkReassignBatchSize,
      );
      expect(chunks.length, 3);
      expect(chunks[0].length, 8);
      expect(chunks[1].length, 8);
      expect(chunks[2].length, 2);
      expect(CustomerRepository.chunkList<int>([], 8), isEmpty);
    });

    test('BulkReassignResult flags full vs partial outcomes accurately', () {
      const fullOk = BulkReassignResult(
        succeededCount: 10,
        failedCustomerIds: [],
        skippedAlreadyOwnedCount: 2,
        registrySkippedInvalidPhoneCount: 1,
      );
      expect(fullOk.isFullSuccess, isTrue);
      expect(fullOk.hasPartialSuccess, isFalse);

      const partial = BulkReassignResult(
        succeededCount: 12,
        failedCustomerIds: ['c_13', 'c_14'],
        lastError: 'permission-denied',
      );
      expect(partial.isFullSuccess, isFalse);
      expect(partial.hasPartialSuccess, isTrue);
    });

    test('actorNameFor trims names and falls back to trimmed email ([NEW-01])', () {
      final padded = AppUser(
        uid: 'u1',
        name: '  أحمد محمد  ',
        email: ' ahmed@company.com ',
        companyId: 'c1',
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: now,
      );
      expect(CustomerRepository.actorNameFor(padded), 'أحمد محمد');

      final whitespaceOnly = padded.copyWith(name: '   ');
      expect(
        CustomerRepository.actorNameFor(whitespaceOnly),
        'ahmed@company.com',
      );
    });

    test('buildSafeUpdateMap diffs against original baseline to avoid concurrent lost updates ([NEW-05])', () {
      final original = Customer(
        id: 'cust_concurrent',
        companyId: 'comp_1',
        name: 'عميل',
        phone: '01012345678',
        phoneNormalized: '201012345678',
        salesId: 'sales_1',
        status: AppConstants.statusFresh,
        price: 1000000,
        notes: 'ملاحظة قديمة',
        createdAt: now,
        updatedAt: now,
      );

      // Concurrent edit by another user moved price, notes, and status to lost
      final concurrentCurrent = original.copyWith(
        status: AppConstants.statusLost,
        price: 2500000,
        notes: 'ملاحظة من زميل',
        lostReason: AppConstants.lostReasonPriceTooHigh,
        lostReasonNote: 'فوق الميزانية',
      );

      // User A only edited status from fresh -> interested
      final userAEdit = original.copyWith(status: AppConstants.statusInterested);
      final map = CustomerRepository.buildSafeUpdateMap(
        updated: userAEdit,
        baseline: original,
        current: concurrentCurrent,
      );

      // Only status + coupled lostReason cleanup + updatedAt should be written
      expect(map.containsKey('price'), isFalse);
      expect(map.containsKey('notes'), isFalse);
      expect(map['status'], AppConstants.statusInterested);
      expect(map['lostReason'], isA<FieldValue>());
      expect(map['lostReasonNote'], isA<FieldValue>());
      expect(map['updatedAt'], isA<FieldValue>());

      // User A editing ONLY price leaves concurrent status/lostReason untouched
      final priceOnly = original.copyWith(price: 1500000);
      final priceMap = CustomerRepository.buildSafeUpdateMap(
        updated: priceOnly,
        baseline: original,
        current: concurrentCurrent,
      );
      expect(priceMap.keys.toSet(), {'price', 'updatedAt'});

      // User A editing lostReason while status stayed lost couples status='lost'
      final lostOriginal = original.copyWith(
        status: AppConstants.statusLost,
        lostReason: AppConstants.lostReasonLocation,
      );
      final lostUpdate = lostOriginal.copyWith(
        lostReason: AppConstants.lostReasonPriceTooHigh,
      );
      final lostMap = CustomerRepository.buildSafeUpdateMap(
        updated: lostUpdate,
        baseline: lostOriginal,
        current: original.copyWith(status: AppConstants.statusInterested),
      );
      expect(lostMap['status'], AppConstants.statusLost);
      expect(lostMap['lostReason'], AppConstants.lostReasonPriceTooHigh);
      expect(lostMap['lostReasonNote'], isA<FieldValue>());
    });

    test('Validation rejects negative/NaN prices, invalid enums, and overlong notes', () {
      expect(
        () => CustomerRepository.validatePrice(-1),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CustomerRepository.validatePrice(double.nan),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CustomerRepository.validatePrice(AppConstants.maxCustomerPrice + 1),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CustomerRepository.validateLeadSource('unknown'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CustomerRepository.validateFollowUpType('sms'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CustomerRepository.normalizeOptionalText('a' * 501, 500),
        throwsA(isA<FormatException>()),
      );
      expect(CustomerRepository.clampText('  abcdef  ', 4), 'abcd');
    });
  });
}
