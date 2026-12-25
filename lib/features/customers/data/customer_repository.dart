import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/phone_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_model.dart';
import '../../notifications/data/notification_repository.dart';
import '../domain/customer_activity_model.dart';
import '../domain/customer_model.dart';

class DuplicatePhoneException implements Exception {
  final String message;
  const DuplicatePhoneException(this.message);

  @override
  String toString() => message;
}

class BulkReassignResult {
  final int succeededCount;
  final List<String> failedCustomerIds;
  final Object? lastError;
  final int skippedAlreadyOwnedCount;
  final int registrySkippedInvalidPhoneCount;
  final int notificationFailureCount;

  const BulkReassignResult({
    required this.succeededCount,
    required this.failedCustomerIds,
    this.lastError,
    this.skippedAlreadyOwnedCount = 0,
    this.registrySkippedInvalidPhoneCount = 0,
    this.notificationFailureCount = 0,
  });

  bool get isFullSuccess => failedCustomerIds.isEmpty && lastError == null;
  bool get hasPartialSuccess =>
      succeededCount > 0 && failedCustomerIds.isNotEmpty;
}

class CustomerRepository {
  final FirebaseFirestore _firestore;
  final NotificationRepository? _notificationRepository;

  CustomerRepository({
    FirebaseFirestore? firestore,
    NotificationRepository? notificationRepository,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _notificationRepository = notificationRepository;

  CollectionReference<Map<String, dynamic>> get _customersCol =>
      _firestore.collection(AppConstants.colCustomers);

  CollectionReference<Map<String, dynamic>> get _registryCol =>
      _firestore.collection(AppConstants.colPhoneRegistry);

  CollectionReference<Map<String, dynamic>> get _usersCol =>
      _firestore.collection(AppConstants.colUsers);

  CollectionReference<Map<String, dynamic>> _activitiesCol(String customerId) =>
      _customersCol.doc(customerId).collection(AppConstants.colActivities);

  // ---------------------------------------------------------------------------
  // Feature 5: Forward-only operational timestamp constants
  // ---------------------------------------------------------------------------

  static const Set<String> contactedStatuses = {
    AppConstants.statusContacted,
    AppConstants.statusInterested,
    AppConstants.statusFollowUp,
    AppConstants.statusClosed,
  };

  /// Confirmed contact activity types that stamp write-once `firstContactedAt`.
  /// Excludes unconfirmed attempts (`call_attempt`, `whatsapp_attempt`) and `note`.
  static const Set<String> confirmedContactActivityTypes = {
    AppConstants.activityCall,
    AppConstants.activityWhatsapp,
    AppConstants.activitySiteVisit,
    AppConstants.activityMeeting,
  };

  /// Whether logging [activityType] should stamp write-once `firstContactedAt`
  /// on [liveCustomer]. Restricted to `fresh` leads so legacy already-contacted
  /// or closed leads are never backfilled with late timestamps.
  @visibleForTesting
  static bool shouldStampFirstContactOnActivity({
    required Customer liveCustomer,
    required String activityType,
  }) {
    return liveCustomer.firstContactedAt == null &&
        liveCustomer.status == AppConstants.statusFresh &&
        confirmedContactActivityTypes.contains(activityType);
  }

  // ---------------------------------------------------------------------------
  // Pure helpers (exposed for thorough unit testing)
  // ---------------------------------------------------------------------------

  @visibleForTesting
  static String clampText(String text, int maxLength) {
    final trimmed = text.trim();
    if (trimmed.length <= maxLength) return trimmed;
    return trimmed.substring(0, maxLength);
  }

  @visibleForTesting
  static String? normalizeOptionalText(String? text, int maxLength) {
    if (text == null) return null;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxLength) {
      throw const FormatException(AppConstants.msgTextTooLong);
    }
    return trimmed;
  }

  @visibleForTesting
  static String? resolveRegistryPhone(Customer customer) {
    return PhoneUtils.normalizeEgyptianPhone(customer.phoneNormalized) ??
        PhoneUtils.normalizeEgyptianPhone(customer.phone);
  }

  @visibleForTesting
  static List<List<T>> chunkList<T>(List<T> items, int chunkSize) {
    if (items.isEmpty) return const [];
    final size = chunkSize > 0 ? chunkSize : 1;
    final chunks = <List<T>>[];
    for (var i = 0; i < items.length; i += size) {
      final end = (i + size < items.length) ? i + size : items.length;
      chunks.add(items.sublist(i, end));
    }
    return chunks;
  }

  @visibleForTesting
  static void validatePrice(double price) {
    if (!price.isFinite || price < 0 || price > AppConstants.maxCustomerPrice) {
      throw const FormatException(AppConstants.msgInvalidPrice);
    }
  }

  @visibleForTesting
  static void validateStatus(String status) {
    if (!AppConstants.allStatuses.contains(status)) {
      throw const FormatException(AppConstants.msgInvalidStatus);
    }
  }

  @visibleForTesting
  static String? validateLeadSource(String? leadSource) {
    if (leadSource == null || leadSource.trim().isEmpty) return null;
    final value = leadSource.trim();
    if (!AppConstants.allLeadSources.contains(value)) {
      throw const FormatException(AppConstants.msgInvalidLeadSource);
    }
    return value;
  }

  @visibleForTesting
  static String? validateLostReason({
    required String status,
    required String? lostReason,
    bool requireWhenLost = true,
  }) {
    if (status != AppConstants.statusLost) return null;
    if (lostReason == null || lostReason.trim().isEmpty) {
      if (requireWhenLost) {
        throw const FormatException(AppConstants.msgLostReasonRequired);
      }
      return null;
    }
    final value = lostReason.trim();
    if (!AppConstants.allLostReasons.contains(value)) {
      throw const FormatException(AppConstants.msgInvalidLostReason);
    }
    return value;
  }

  @visibleForTesting
  static String? validateFollowUpType(String? followUpType) {
    if (followUpType == null || followUpType.trim().isEmpty) return null;
    final value = followUpType.trim();
    if (!AppConstants.allFollowUpTypes.contains(value)) {
      throw const FormatException(AppConstants.msgInvalidFollowUpType);
    }
    return value;
  }

  static void _validateActor({
    required String actorId,
    required String actorName,
  }) {
    if (actorId.trim().isEmpty || actorName.trim().isEmpty) {
      throw const FormatException(AppConstants.msgInvalidActor);
    }
  }

  static String _cleanActorName(String actorName) =>
      clampText(actorName, AppConstants.maxActorNameLength);

  static String _formatFollowUpDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }

  static String _formatPrice(double price) {
    if (price == price.roundToDouble()) {
      return '${price.toInt()} ${AppConstants.currency}';
    }
    return '${price.toStringAsFixed(2)} ${AppConstants.currency}';
  }

  /// Returns a trimmed, clamped actor display name matching Firestore rules
  /// (`matchesActorName`, [NEW-01]). Falls back to email if `name` is blank.
  static String actorNameFor(AppUser user) {
    final trimmedName = user.name.trim();
    final raw = trimmedName.isNotEmpty ? trimmedName : user.email.trim();
    return clampText(raw, AppConstants.maxActorNameLength);
  }

  /// Builds a targeted update map that NEVER overwrites immutable fields
  /// (`companyId`, `phone`, `phoneNormalized`, `salesId`, `createdAt`),
  /// archive fields, or follow-up fields, sets `updatedAt` to serverTimestamp,
  /// and uses `FieldValue.delete()` when clearing nullable fields
  /// ([SEC-09], [SEC-10]).
  ///
  /// When [baseline] is the user's edit-session snapshot (`original`), only
  /// fields changed relative to [baseline] are written so concurrent edits to
  /// other fields on [current] are never reverted ([NEW-05]). `status`,
  /// `lostReason`, and `lostReasonNote` are treated as a coupled group so
  /// `validLostReasonState` invariants hold across concurrent status edits.
  @visibleForTesting
  static Map<String, dynamic> buildSafeUpdateMap({
    required Customer updated,
    Customer? baseline,
    Customer? current,
  }) {
    final cleanStatus = updated.status;
    validateStatus(cleanStatus);
    validatePrice(updated.price);

    final cleanName = updated.name.trim();
    final nameChanged = baseline == null || cleanName != baseline.name.trim();
    if (nameChanged) {
      if (cleanName.isEmpty) {
        throw const FormatException(AppConstants.msgRequiredField);
      }
      if (cleanName.length > AppConstants.maxNameLength) {
        throw const FormatException(AppConstants.msgTextTooLong);
      }
    }

    final cleanNotes = normalizeOptionalText(
      updated.notes,
      AppConstants.maxCustomerNotesLength,
    );
    final cleanEmail = normalizeOptionalText(
      updated.email,
      AppConstants.maxEmailLength,
    );
    final cleanProjectId = normalizeOptionalText(updated.projectId, 128);
    final cleanProjectName = normalizeOptionalText(updated.projectName, 200);
    final cleanUnitId = normalizeOptionalText(updated.unitId, 128);
    final cleanUnitName = normalizeOptionalText(updated.unitName, 200);
    final cleanLeadSource = validateLeadSource(updated.leadSource);
    final cleanLeadSourceNote = cleanLeadSource == null
        ? null
        : normalizeOptionalText(
            updated.leadSourceNote,
            AppConstants.maxShortNoteLength,
          );

    final isLegacyLostUntouched = baseline != null &&
        baseline.status == AppConstants.statusLost &&
        cleanStatus == AppConstants.statusLost &&
        updated.lostReason == baseline.lostReason &&
        updated.lostReasonNote == baseline.lostReasonNote &&
        (updated.lostReason == null || updated.lostReason!.isEmpty);

    final cleanLostReason = validateLostReason(
      status: cleanStatus,
      lostReason: updated.lostReason,
      requireWhenLost: !isLegacyLostUntouched,
    );
    final cleanLostReasonNote = cleanStatus == AppConstants.statusLost
        ? normalizeOptionalText(
            updated.lostReasonNote,
            AppConstants.maxShortNoteLength,
          )
        : null;

    final map = <String, dynamic>{
      'updatedAt': FieldValue.serverTimestamp(),
    };

    void putStringOrDelete(String key, String? next, String? prev) {
      if (baseline != null && next == prev) return;
      map[key] = next ?? FieldValue.delete();
    }

    if (nameChanged) {
      map['name'] = cleanName;
    }

    if (baseline == null || updated.price != baseline.price) {
      map['price'] = updated.price;
    }

    putStringOrDelete('notes', cleanNotes, baseline?.notes);
    putStringOrDelete('email', cleanEmail, baseline?.email);
    putStringOrDelete('projectId', cleanProjectId, baseline?.projectId);
    putStringOrDelete('projectName', cleanProjectName, baseline?.projectName);
    putStringOrDelete('unitId', cleanUnitId, baseline?.unitId);
    putStringOrDelete('unitName', cleanUnitName, baseline?.unitName);

    // Couple leadSource + leadSourceNote when leadSource is cleared
    final prevLeadSource = baseline?.leadSource;
    final prevLeadSourceNote = baseline?.leadSourceNote;
    if (baseline == null ||
        cleanLeadSource != prevLeadSource ||
        cleanLeadSourceNote != prevLeadSourceNote) {
      if (cleanLeadSource == null) {
        map['leadSource'] = FieldValue.delete();
        map['leadSourceNote'] = FieldValue.delete();
      } else {
        if (baseline == null || cleanLeadSource != prevLeadSource) {
          map['leadSource'] = cleanLeadSource;
        }
        if (baseline == null || cleanLeadSourceNote != prevLeadSourceNote) {
          map['leadSourceNote'] = cleanLeadSourceNote ?? FieldValue.delete();
        }
      }
    }

    // Couple status + lostReason + lostReasonNote so concurrent edits cannot
    // violate Firestore's validLostReasonState rule ([NEW-05]).
    final statusChanged = baseline == null || cleanStatus != baseline.status;
    final prevLostReason = baseline?.lostReason;
    final prevLostReasonNote = baseline?.lostReasonNote;
    final lostFieldsChanged = baseline == null ||
        cleanLostReason != prevLostReason ||
        cleanLostReasonNote != prevLostReasonNote;

    if (statusChanged) {
      map['status'] = cleanStatus;
      if (cleanStatus != AppConstants.statusLost) {
        if (baseline == null ||
            current?.lostReason != null ||
            current?.lostReasonNote != null ||
            baseline.lostReason != null ||
            baseline.lostReasonNote != null ||
            baseline.status == AppConstants.statusLost ||
            current?.status == AppConstants.statusLost) {
          map['lostReason'] = FieldValue.delete();
          map['lostReasonNote'] = FieldValue.delete();
        }
      } else {
        map['lostReason'] = cleanLostReason ?? FieldValue.delete();
        map['lostReasonNote'] = cleanLostReasonNote ?? FieldValue.delete();
      }
    } else if (cleanStatus == AppConstants.statusLost && lostFieldsChanged) {
      // Keep status coupled as 'lost' in case another user moved `current` away
      map['status'] = AppConstants.statusLost;
      map['lostReason'] = cleanLostReason ?? FieldValue.delete();
      map['lostReasonNote'] = cleanLostReasonNote ?? FieldValue.delete();
    } else if (cleanStatus != AppConstants.statusLost &&
        (baseline.lostReason != null || baseline.lostReasonNote != null)) {
      map['lostReason'] = FieldValue.delete();
      map['lostReasonNote'] = FieldValue.delete();
    }

    // Feature 5: Forward-only operational timestamps on status transitions.
    // Never backfill legacy customers already past `fresh` or already closed/lost.
    if (map.containsKey('status')) {
      final effectivePrevStatus = current?.status ?? baseline?.status;
      final existingFirstContactedAt =
          current?.firstContactedAt ?? baseline?.firstContactedAt;

      if (effectivePrevStatus == AppConstants.statusFresh &&
          existingFirstContactedAt == null &&
          contactedStatuses.contains(cleanStatus)) {
        map['firstContactedAt'] = FieldValue.serverTimestamp();
      }

      if (cleanStatus == AppConstants.statusClosed) {
        if (effectivePrevStatus != AppConstants.statusClosed) {
          map['closedAt'] = FieldValue.serverTimestamp();
        }
        if (current == null ||
            current.lostAt != null ||
            baseline?.lostAt != null ||
            effectivePrevStatus == AppConstants.statusLost) {
          map['lostAt'] = FieldValue.delete();
        }
      } else if (cleanStatus == AppConstants.statusLost) {
        if (effectivePrevStatus != AppConstants.statusLost) {
          map['lostAt'] = FieldValue.serverTimestamp();
        }
        if (current == null ||
            current.closedAt != null ||
            baseline?.closedAt != null ||
            effectivePrevStatus == AppConstants.statusClosed) {
          map['closedAt'] = FieldValue.delete();
        }
      } else {
        if (current == null ||
            current.closedAt != null ||
            baseline?.closedAt != null ||
            effectivePrevStatus == AppConstants.statusClosed) {
          map['closedAt'] = FieldValue.delete();
        }
        if (current == null ||
            current.lostAt != null ||
            baseline?.lostAt != null ||
            effectivePrevStatus == AppConstants.statusLost) {
          map['lostAt'] = FieldValue.delete();
        }
      }
    }

    return map;
  }

  CustomerActivity _makeActivity({
    required String id,
    required String companyId,
    required String customerId,
    required String type,
    required String actorId,
    required String actorName,
    required String summary,
    String? oldValue,
    String? newValue,
  }) {
    final safeOld = oldValue == null
        ? null
        : clampText(oldValue, AppConstants.maxActivityMetaValueLength);
    final safeNew = newValue == null
        ? null
        : clampText(newValue, AppConstants.maxActivityMetaValueLength);
    return CustomerActivity(
      id: id,
      companyId: companyId,
      customerId: customerId,
      type: type,
      actorId: actorId.trim(),
      actorName: _cleanActorName(actorName),
      summary: clampText(summary, AppConstants.maxActivitySummaryLength),
      oldValue: (safeOld != null && safeOld.isNotEmpty) ? safeOld : null,
      newValue: (safeNew != null && safeNew.isNotEmpty) ? safeNew : null,
      createdAt: DateTime.now(),
    );
  }

  // ---------------------------------------------------------------------------
  // Streams
  // ---------------------------------------------------------------------------

  /// Stream of customers for a specific sales employee.
  /// Enforces companyId and salesId filter matching Firestore security rules.
  Stream<List<Customer>> watchCustomersForSales({
    required String companyId,
    required String salesId,
  }) {
    return _customersCol
        .where('companyId', isEqualTo: companyId)
        .where('salesId', isEqualTo: salesId)
        .snapshots()
        .map((snapshot) {
      final list =
          snapshot.docs.map((doc) => Customer.fromFirestore(doc)).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// Stream of all customers in a company for Admin view.
  Stream<List<Customer>> watchAllCustomersForAdmin(String companyId) {
    return _customersCol
        .where('companyId', isEqualTo: companyId)
        .snapshots()
        .map((snapshot) {
      final list =
          snapshot.docs.map((doc) => Customer.fromFirestore(doc)).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// Live stream for a single customer document.
  Stream<Customer?> watchCustomerById(String customerId) {
    final trimmed = customerId.trim();
    if (trimmed.isEmpty) return Stream.value(null);
    return _customersCol.doc(trimmed).snapshots().map((doc) {
      if (!doc.exists) return null;
      return Customer.fromFirestore(doc);
    });
  }

  /// Streams activity timeline entries for a customer.
  /// Filters `.where('companyId', isEqualTo: companyId)` with NO `.orderBy(...)`
  /// and sorts client-side (createdAt desc, tie-break id desc) so zero
  /// composite indexes are needed ([SEC-17]).
  Stream<List<CustomerActivity>> watchActivities({
    required String customerId,
    required String companyId,
  }) {
    final trimmedCustomerId = customerId.trim();
    final trimmedCompanyId = companyId.trim();
    if (trimmedCustomerId.isEmpty || trimmedCompanyId.isEmpty) {
      return Stream.value(const []);
    }
    return _activitiesCol(trimmedCustomerId)
        .where('companyId', isEqualTo: trimmedCompanyId)
        .where('customerId', isEqualTo: trimmedCustomerId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => CustomerActivity.fromFirestore(doc))
          .toList();
      list.sort((a, b) {
        final cmp = b.createdAt.compareTo(a.createdAt);
        if (cmp != 0) return cmp;
        return b.id.compareTo(a.id);
      });
      return list;
    });
  }

  // ---------------------------------------------------------------------------
  // Customer Creation & Targeted Updates
  // ---------------------------------------------------------------------------

  /// Atomic customer creation with duplicate phone protection and optional
  /// initial P1 fields + activity logging in the same transaction.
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
    final phoneNormalized = PhoneUtils.normalizeEgyptianPhone(rawPhone);
    if (phoneNormalized == null) {
      throw const FormatException(AppConstants.msgInvalidPhone);
    }

    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const FormatException(AppConstants.msgRequiredField);
    }
    if (cleanName.length > AppConstants.maxNameLength) {
      throw const FormatException(AppConstants.msgTextTooLong);
    }

    final cleanEmail =
        normalizeOptionalText(email, AppConstants.maxEmailLength);
    validateStatus(status);
    validatePrice(price);

    final cleanProjectId = normalizeOptionalText(projectId, 128);
    final cleanProjectName = normalizeOptionalText(projectName, 200);
    final cleanUnitId = normalizeOptionalText(unitId, 128);
    final cleanUnitName = normalizeOptionalText(unitName, 200);
    final cleanNotes =
        normalizeOptionalText(notes, AppConstants.maxCustomerNotesLength);

    final cleanLeadSource = validateLeadSource(leadSource);
    final cleanLeadSourceNote = cleanLeadSource == null
        ? null
        : normalizeOptionalText(
            leadSourceNote,
            AppConstants.maxShortNoteLength,
          );

    final cleanLostReason = validateLostReason(
      status: status,
      lostReason: lostReason,
      requireWhenLost: true,
    );
    final cleanLostReasonNote = status == AppConstants.statusLost
        ? normalizeOptionalText(
            lostReasonNote,
            AppConstants.maxShortNoteLength,
          )
        : null;

    final hasAnyFollowUp = nextFollowUpAt != null ||
        (followUpType != null && followUpType.trim().isNotEmpty) ||
        (followUpNote != null && followUpNote.trim().isNotEmpty);
    String? cleanFollowUpType;
    String? cleanFollowUpNote;
    if (hasAnyFollowUp) {
      if (nextFollowUpAt == null) {
        throw const FormatException(AppConstants.msgInvalidFollowUpDate);
      }
      cleanFollowUpType = validateFollowUpType(followUpType);
      if (cleanFollowUpType == null) {
        throw const FormatException(AppConstants.msgInvalidFollowUpType);
      }
      cleanFollowUpNote = normalizeOptionalText(
        followUpNote,
        AppConstants.maxShortNoteLength,
      );
    }

    final shouldLogActivity = actorId != null && actorId.trim().isNotEmpty;
    if (shouldLogActivity) {
      _validateActor(actorId: actorId, actorName: actorName ?? '');
    }

    final registryDocId = '${companyId}_$phoneNormalized';
    final registryRef = _registryCol.doc(registryDocId);
    final customerRef = _customersCol.doc();

    String? existingSalesOwnerId;

    await _firestore.runTransaction((transaction) async {
      // [SEC-16]: Reset on every transaction retry attempt.
      existingSalesOwnerId = null;

      final registrySnapshot = await transaction.get(registryRef);

      if (registrySnapshot.exists) {
        if (isAdmin) {
          final data = registrySnapshot.data() ?? {};
          final existingSalesId = data['salesId'];
          if (existingSalesId is String && existingSalesId.isNotEmpty) {
            existingSalesOwnerId = existingSalesId;
          }
        }
        throw const DuplicatePhoneException(AppConstants.msgDuplicateSales);
      }

      // 1. Create phone registry entry
      transaction.set(registryRef, {
        'companyId': companyId,
        'phoneNormalized': phoneNormalized,
        'customerId': customerRef.id,
        'salesId': salesId,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 2. Create customer entry with server timestamps ([SEC-10])
      final customerData = <String, dynamic>{
        'companyId': companyId,
        'name': cleanName,
        'phone': rawPhone.trim(),
        'phoneNormalized': phoneNormalized,
        'email': ?cleanEmail,
        'salesId': salesId,
        'status': status,
        'projectId': ?cleanProjectId,
        'projectName': ?cleanProjectName,
        'unitId': ?cleanUnitId,
        'unitName': ?cleanUnitName,
        'price': price,
        'notes': ?cleanNotes,
        'leadSource': ?cleanLeadSource,
        'leadSourceNote': ?cleanLeadSourceNote,
        'lostReason': ?cleanLostReason,
        'lostReasonNote': ?cleanLostReasonNote,
        if (nextFollowUpAt != null)
          'nextFollowUpAt': Timestamp.fromDate(nextFollowUpAt),
        'followUpType': ?cleanFollowUpType,
        'followUpNote': ?cleanFollowUpNote,
        if (contactedStatuses.contains(status))
          'firstContactedAt': FieldValue.serverTimestamp(),
        if (status == AppConstants.statusClosed)
          'closedAt': FieldValue.serverTimestamp(),
        if (status == AppConstants.statusLost)
          'lostAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      transaction.set(customerRef, customerData);

      // 3. Log creation (+ optional initial follow-up) atomically
      if (shouldLogActivity) {
        final createdActRef = _activitiesCol(customerRef.id).doc();
        final createdSummary = cleanLeadSource != null
            ? 'تمت إضافة العميل ($cleanName) - المصدر: ${AppConstants.leadSourceLabel(cleanLeadSource)}'
            : 'تمت إضافة العميل ($cleanName)';
        final createdAct = _makeActivity(
          id: createdActRef.id,
          companyId: companyId,
          customerId: customerRef.id,
          type: AppConstants.activityCreated,
          actorId: actorId,
          actorName: actorName!,
          summary: createdSummary,
          newValue: AppConstants.statusLabel(status),
        );
        transaction.set(createdActRef, createdAct.toCreateMap());

        if (nextFollowUpAt != null && cleanFollowUpType != null) {
          final followUpActRef = _activitiesCol(customerRef.id).doc();
          final formattedDate = _formatFollowUpDate(nextFollowUpAt);
          final typeLabel = AppConstants.followUpTypeLabel(cleanFollowUpType);
          final noteSuffix =
              cleanFollowUpNote != null ? ' - $cleanFollowUpNote' : '';
          final followUpAct = _makeActivity(
            id: followUpActRef.id,
            companyId: companyId,
            customerId: customerRef.id,
            type: AppConstants.activityFollowUpScheduled,
            actorId: actorId,
            actorName: actorName,
            summary: 'تمت جدولة متابعة ($typeLabel) في $formattedDate$noteSuffix',
            newValue: '$typeLabel • $formattedDate',
          );
          transaction.set(followUpActRef, followUpAct.toCreateMap());
        }
      }
    }).catchError((Object error) async {
      if (error is DuplicatePhoneException &&
          isAdmin &&
          existingSalesOwnerId != null) {
        final salesName = await resolveSalesName(existingSalesOwnerId!);
        // [SEC-16]: Never fall back to raw UID in user-visible duplicate error.
        final displayOwner = (salesName != null && salesName.trim().isNotEmpty)
            ? salesName.trim()
            : AppConstants.msgUnknownEmployee;
        throw DuplicatePhoneException(
          '${AppConstants.msgDuplicateAdminPrefix}$displayOwner',
        );
      }
      throw error;
    });

    return customerRef.id;
  }

  /// Safe targeted customer update ([SEC-09], [SEC-10]).
  /// Never overwrites `companyId`, `phone`, `phoneNormalized`, `salesId`,
  /// `createdAt`, or follow-up fields. Uses `FieldValue.delete()` for cleared
  /// nullable fields and `FieldValue.serverTimestamp()` for `updatedAt`.
  ///
  /// When [actorId] and [actorName] are provided, delegates to
  /// [updateCustomerFields] to perform a transactional diff + activity logging.
  Future<void> updateCustomer(
    Customer customer, {
    Customer? original,
    String? actorId,
    String? actorName,
  }) async {
    if (actorId != null && actorName != null) {
      await updateCustomerFields(
        original: original ?? customer,
        updated: customer,
        actorId: actorId,
        actorName: actorName,
      );
      return;
    }

    final updateMap = buildSafeUpdateMap(
      updated: customer,
      baseline: original,
    );
    await _customersCol.doc(customer.id).update(updateMap);
  }

  /// Transactional customer field update with automatic diff activity logging.
  /// Never modifies `companyId`, `phone`, `phoneNormalized`, `salesId`,
  /// `createdAt`, or follow-up fields.
  Future<void> updateCustomerFields({
    required Customer original,
    required Customer updated,
    required String actorId,
    required String actorName,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);

    final customerRef = _customersCol.doc(updated.id);

    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(customerRef);
      if (!snap.exists) {
        throw const FormatException(AppConstants.msgCustomerNotFound);
      }
      final current = Customer.fromFirestore(snap);

      final updateMap = buildSafeUpdateMap(
        updated: updated,
        baseline: original,
        current: current,
      );
      transaction.update(customerRef, updateMap);

      // Append automatic immutable activities only for fields actually written,
      // deriving oldValue from live `current` ([NEW-05], [NEW-07]).
      if (updateMap.containsKey('status') && updated.status != current.status) {
        final actRef = _activitiesCol(current.id).doc();
        final oldLabel = AppConstants.statusLabel(current.status);
        final newLabel = AppConstants.statusLabel(updated.status);
        transaction.set(
          actRef,
          _makeActivity(
            id: actRef.id,
            companyId: current.companyId,
            customerId: current.id,
            type: AppConstants.activityStatusChange,
            actorId: actorId,
            actorName: actorName,
            summary: 'تم تغيير الحالة من "$oldLabel" إلى "$newLabel"',
            oldValue: oldLabel,
            newValue: newLabel,
          ).toCreateMap(),
        );
      }

      if (updateMap.containsKey('price') && updated.price != current.price) {
        final actRef = _activitiesCol(current.id).doc();
        final oldPrice = _formatPrice(current.price);
        final newPrice = _formatPrice(updated.price);
        transaction.set(
          actRef,
          _makeActivity(
            id: actRef.id,
            companyId: current.companyId,
            customerId: current.id,
            type: AppConstants.activityPriceChange,
            actorId: actorId,
            actorName: actorName,
            summary: 'تم تغيير السعر من $oldPrice إلى $newPrice',
            oldValue: oldPrice,
            newValue: newPrice,
          ).toCreateMap(),
        );
      }

      final isLegacyLostUntouched = original.status == AppConstants.statusLost &&
          updated.status == AppConstants.statusLost &&
          updated.lostReason == original.lostReason &&
          updated.lostReasonNote == original.lostReasonNote &&
          (updated.lostReason == null || updated.lostReason!.isEmpty);
      final cleanLostReason = validateLostReason(
        status: updated.status,
        lostReason: updated.lostReason,
        requireWhenLost: !isLegacyLostUntouched,
      );
      final cleanLostReasonNote = updated.status == AppConstants.statusLost
          ? normalizeOptionalText(
              updated.lostReasonNote,
              AppConstants.maxShortNoteLength,
            )
          : null;

      if (updated.status == AppConstants.statusLost &&
          (updateMap.containsKey('lostReason') ||
              updateMap.containsKey('lostReasonNote')) &&
          (cleanLostReason != current.lostReason ||
              cleanLostReasonNote != current.lostReasonNote)) {
        final actRef = _activitiesCol(current.id).doc();
        final oldLabel = current.lostReason != null
            ? AppConstants.lostReasonLabel(current.lostReason!)
            : null;
        final newLabel = cleanLostReason != null
            ? AppConstants.lostReasonLabel(cleanLostReason)
            : '';
        final noteSuffix =
            cleanLostReasonNote != null ? ' - $cleanLostReasonNote' : '';
        transaction.set(
          actRef,
          _makeActivity(
            id: actRef.id,
            companyId: current.companyId,
            customerId: current.id,
            type: AppConstants.activityLostReasonUpdated,
            actorId: actorId,
            actorName: actorName,
            summary: 'سبب الخسارة: $newLabel$noteSuffix',
            oldValue: oldLabel,
            newValue: newLabel,
          ).toCreateMap(),
        );
      }

      final cleanNotes = normalizeOptionalText(
        updated.notes,
        AppConstants.maxCustomerNotesLength,
      );
      if (updateMap.containsKey('notes') &&
          cleanNotes != null &&
          cleanNotes != current.notes) {
        final actRef = _activitiesCol(current.id).doc();
        final preview = clampText(cleanNotes, 140);
        transaction.set(
          actRef,
          _makeActivity(
            id: actRef.id,
            companyId: current.companyId,
            customerId: current.id,
            type: AppConstants.activityNote,
            actorId: actorId,
            actorName: actorName,
            summary: 'تم تحديث الملاحظات: $preview',
          ).toCreateMap(),
        );
      }
    });
  }

  /// Full transactional customer edit including optional atomic phone swap
  /// with `phone_registry` cleanup/creation, relative diffing against
  /// [original] baseline, and immutable activity logging.
  ///
  /// NEVER writes `companyId`, `salesId`, `createdAt`, follow-up fields, or
  /// archive fields. Rejects edits to archived customers.
  Future<void> updateCustomerFull({
    required Customer original,
    required Customer updated,
    required String actorId,
    required String actorName,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);

    final cleanName = updated.name.trim();
    final nameChangedFromBaseline = cleanName != original.name.trim();
    if (nameChangedFromBaseline) {
      if (cleanName.isEmpty) {
        throw const FormatException(AppConstants.msgRequiredField);
      }
      if (cleanName.length > AppConstants.maxNameLength) {
        throw const FormatException(AppConstants.msgTextTooLong);
      }
    }

    final phoneEditedFromBaseline =
        updated.phone.trim() != original.phone.trim() ||
            updated.phoneNormalized != original.phoneNormalized;
    String? requestedNewNorm;
    if (phoneEditedFromBaseline) {
      requestedNewNorm = PhoneUtils.normalizeEgyptianPhone(updated.phone);
      if (requestedNewNorm == null) {
        throw const FormatException(AppConstants.msgInvalidPhone);
      }
    }

    final actorRef = _usersCol.doc(actorId.trim());
    final customerRef = _customersCol.doc(original.id);

    String? existingSalesOwnerId;

    await _firestore.runTransaction((transaction) async {
      // Reset on every transaction retry attempt ([SEC-16]).
      existingSalesOwnerId = null;

      final actorSnap = await transaction.get(actorRef);
      if (!actorSnap.exists) {
        throw const FormatException(AppConstants.msgAccountDisabled);
      }
      final actor = AppUser.fromFirestore(actorSnap);
      if (!actor.isActive) {
        throw const FormatException(AppConstants.msgAccountDisabled);
      }

      final customerSnap = await transaction.get(customerRef);
      if (!customerSnap.exists) {
        throw const FormatException(AppConstants.msgCustomerNotFound);
      }
      final current = Customer.fromFirestore(customerSnap);

      if (actor.companyId != current.companyId) {
        throw const FormatException(AppConstants.msgLeadReassignedAway);
      }
      final isAdmin = actor.isAdmin && actor.isActive;
      if (!isAdmin && current.salesId != actor.uid) {
        throw const FormatException(AppConstants.msgLeadReassignedAway);
      }
      if (current.isArchived) {
        throw const FormatException(AppConstants.msgCannotEditArchived);
      }

      final isPhoneNormSwap = requestedNewNorm != null &&
          requestedNewNorm != current.phoneNormalized;

      DocumentReference<Map<String, dynamic>>? newRegRef;
      DocumentSnapshot<Map<String, dynamic>>? newRegSnap;
      DocumentReference<Map<String, dynamic>>? oldRegRef;
      DocumentSnapshot<Map<String, dynamic>>? oldRegSnap;
      String? newRegExistingCustomerId;
      String? newRegExistingSalesId;

      if (isPhoneNormSwap) {
        newRegRef = _registryCol.doc('${current.companyId}_$requestedNewNorm');
        newRegSnap = await transaction.get(newRegRef);
        if (newRegSnap.exists) {
          final regData = newRegSnap.data() ?? const {};
          newRegExistingCustomerId = regData['customerId'] as String?;
          newRegExistingSalesId = regData['salesId'] as String?;
          if (newRegExistingCustomerId != current.id) {
            if (isAdmin) {
              final existingOwner = regData['salesId'];
              if (existingOwner is String && existingOwner.isNotEmpty) {
                existingSalesOwnerId = existingOwner;
              }
            }
            throw const DuplicatePhoneException(AppConstants.msgDuplicateSales);
          }
        }

        final oldNorm = resolveRegistryPhone(current);
        if (oldNorm != null &&
            oldNorm.isNotEmpty &&
            oldNorm != requestedNewNorm) {
          oldRegRef = _registryCol.doc('${current.companyId}_$oldNorm');
          oldRegSnap = await transaction.get(oldRegRef);
        }
      }

      final updateMap = buildSafeUpdateMap(
        updated: updated,
        baseline: original,
        current: current,
      );

      final cleanPhone = updated.phone.trim();
      if (isPhoneNormSwap) {
        updateMap['phone'] = cleanPhone;
        updateMap['phoneNormalized'] = requestedNewNorm;
      }

      // If nothing besides updatedAt changed, skip empty writes & logs
      if (updateMap.keys.length <= 1) return;

      // 1. Atomic phone_registry swap (only when phoneNormalized changed)
      if (isPhoneNormSwap && newRegRef != null && newRegSnap != null) {
        if (oldRegRef != null &&
            oldRegSnap != null &&
            oldRegSnap.exists &&
            oldRegSnap.data()?['customerId'] == current.id) {
          transaction.delete(oldRegRef);
        }
        if (!newRegSnap.exists) {
          transaction.set(newRegRef, {
            'companyId': current.companyId,
            'phoneNormalized': requestedNewNorm,
            'customerId': current.id,
            'salesId': current.salesId,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } else if (newRegExistingSalesId != current.salesId && isAdmin) {
          transaction.update(newRegRef, {'salesId': current.salesId});
        }
      }

      // 2. Update customer document
      transaction.update(customerRef, updateMap);

      // 3. Log targeted activities atomically in same transaction
      if (updateMap.containsKey('status') && updated.status != current.status) {
        final actRef = _activitiesCol(current.id).doc();
        final oldLabel = AppConstants.statusLabel(current.status);
        final newLabel = AppConstants.statusLabel(updated.status);
        transaction.set(
          actRef,
          _makeActivity(
            id: actRef.id,
            companyId: current.companyId,
            customerId: current.id,
            type: AppConstants.activityStatusChange,
            actorId: actorId,
            actorName: actorName,
            summary: 'تم تغيير الحالة من "$oldLabel" إلى "$newLabel"',
            oldValue: oldLabel,
            newValue: newLabel,
          ).toCreateMap(),
        );
      }

      if (updateMap.containsKey('price') && updated.price != current.price) {
        final actRef = _activitiesCol(current.id).doc();
        final oldPrice = _formatPrice(current.price);
        final newPrice = _formatPrice(updated.price);
        transaction.set(
          actRef,
          _makeActivity(
            id: actRef.id,
            companyId: current.companyId,
            customerId: current.id,
            type: AppConstants.activityPriceChange,
            actorId: actorId,
            actorName: actorName,
            summary: 'تم تغيير السعر من $oldPrice إلى $newPrice',
            oldValue: oldPrice,
            newValue: newPrice,
          ).toCreateMap(),
        );
      }

      final isLegacyLostUntouched = original.status == AppConstants.statusLost &&
          updated.status == AppConstants.statusLost &&
          updated.lostReason == original.lostReason &&
          updated.lostReasonNote == original.lostReasonNote &&
          (updated.lostReason == null || updated.lostReason!.isEmpty);
      final cleanLostReason = validateLostReason(
        status: updated.status,
        lostReason: updated.lostReason,
        requireWhenLost: !isLegacyLostUntouched,
      );
      final cleanLostReasonNote = updated.status == AppConstants.statusLost
          ? normalizeOptionalText(
              updated.lostReasonNote,
              AppConstants.maxShortNoteLength,
            )
          : null;

      if (updated.status == AppConstants.statusLost &&
          (updateMap.containsKey('lostReason') ||
              updateMap.containsKey('lostReasonNote')) &&
          (cleanLostReason != current.lostReason ||
              cleanLostReasonNote != current.lostReasonNote)) {
        final actRef = _activitiesCol(current.id).doc();
        final oldLabel = current.lostReason != null
            ? AppConstants.lostReasonLabel(current.lostReason!)
            : null;
        final newLabel = cleanLostReason != null
            ? AppConstants.lostReasonLabel(cleanLostReason)
            : '';
        final noteSuffix =
            cleanLostReasonNote != null ? ' - $cleanLostReasonNote' : '';
        transaction.set(
          actRef,
          _makeActivity(
            id: actRef.id,
            companyId: current.companyId,
            customerId: current.id,
            type: AppConstants.activityLostReasonUpdated,
            actorId: actorId,
            actorName: actorName,
            summary: 'سبب الخسارة: $newLabel$noteSuffix',
            oldValue: oldLabel,
            newValue: newLabel,
          ).toCreateMap(),
        );
      }

      // Summary activity for general edited fields
      final cleanEmail = normalizeOptionalText(
        updated.email,
        AppConstants.maxEmailLength,
      );
      final cleanProjectId = normalizeOptionalText(updated.projectId, 128);
      final cleanProjectName = normalizeOptionalText(updated.projectName, 200);
      final cleanUnitId = normalizeOptionalText(updated.unitId, 128);
      final cleanUnitName = normalizeOptionalText(updated.unitName, 200);
      final cleanLeadSource = validateLeadSource(updated.leadSource);
      final cleanLeadSourceNote = cleanLeadSource == null
          ? null
          : normalizeOptionalText(
              updated.leadSourceNote,
              AppConstants.maxShortNoteLength,
            );
      final cleanNotes = normalizeOptionalText(
        updated.notes,
        AppConstants.maxCustomerNotesLength,
      );

      final changedFields = <String>[];
      String? singleOld;
      String? singleNew;
      String? singleSummary;

      if (updateMap.containsKey('name') && cleanName != current.name) {
        changedFields.add('الاسم');
        singleOld = current.name;
        singleNew = cleanName;
        singleSummary = 'تم تعديل الاسم من "${current.name}" إلى "$cleanName"';
      }
      if (isPhoneNormSwap && cleanPhone != current.phone) {
        changedFields.add('الهاتف');
        singleOld = current.phone;
        singleNew = cleanPhone;
        singleSummary =
            'تم تعديل رقم الهاتف من "${current.phone}" إلى "$cleanPhone"';
      }
      if (updateMap.containsKey('email') && cleanEmail != current.email) {
        changedFields.add('البريد الإلكتروني');
        singleOld = current.email;
        singleNew = cleanEmail;
        singleSummary = cleanEmail != null
            ? 'تم تعديل البريد الإلكتروني إلى "$cleanEmail"'
            : 'تم مسح البريد الإلكتروني';
      }
      if ((updateMap.containsKey('projectId') ||
              updateMap.containsKey('projectName')) &&
          (cleanProjectId != current.projectId ||
              cleanProjectName != current.projectName)) {
        changedFields.add('المشروع');
        singleOld = current.projectName;
        singleNew = cleanProjectName;
        singleSummary = cleanProjectName != null
            ? 'تم تعديل المشروع إلى "$cleanProjectName"'
            : 'تم إلغاء ربط المشروع';
      }
      if ((updateMap.containsKey('unitId') ||
              updateMap.containsKey('unitName')) &&
          (cleanUnitId != current.unitId || cleanUnitName != current.unitName)) {
        changedFields.add('الوحدة');
        singleOld = current.unitName;
        singleNew = cleanUnitName;
        singleSummary = cleanUnitName != null
            ? 'تم تعديل الوحدة إلى "$cleanUnitName"'
            : 'تم إلغاء ربط الوحدة';
      }
      if ((updateMap.containsKey('leadSource') ||
              updateMap.containsKey('leadSourceNote')) &&
          (cleanLeadSource != current.leadSource ||
              cleanLeadSourceNote != current.leadSourceNote)) {
        changedFields.add('مصدر العميل');
        singleOld = current.leadSource != null
            ? AppConstants.leadSourceLabel(current.leadSource!)
            : null;
        singleNew = cleanLeadSource != null
            ? AppConstants.leadSourceLabel(cleanLeadSource)
            : null;
        singleSummary = singleNew != null
            ? 'تم تعديل مصدر العميل إلى "$singleNew"'
            : 'تم مسح مصدر العميل';
      }
      if (updateMap.containsKey('notes') && cleanNotes != current.notes) {
        changedFields.add('الملاحظات');
        singleSummary = cleanNotes != null
            ? 'تم تعديل الملاحظات: ${clampText(cleanNotes, 140)}'
            : 'تم مسح الملاحظات';
      }

      if (changedFields.isNotEmpty) {
        final actRef = _activitiesCol(current.id).doc();
        final isSingle = changedFields.length == 1;
        transaction.set(
          actRef,
          _makeActivity(
            id: actRef.id,
            companyId: current.companyId,
            customerId: current.id,
            type: AppConstants.activityCustomerEdited,
            actorId: actorId,
            actorName: actorName,
            summary: isSingle && singleSummary != null
                ? singleSummary
                : 'تم تعديل بيانات العميل: ${changedFields.join('، ')}',
            oldValue: isSingle ? singleOld : null,
            newValue: isSingle ? singleNew : null,
          ).toCreateMap(),
        );
      }
    }).catchError((Object error) async {
      if (error is DuplicatePhoneException && existingSalesOwnerId != null) {
        final salesName = await resolveSalesName(existingSalesOwnerId!);
        final displayOwner = (salesName != null && salesName.trim().isNotEmpty)
            ? salesName.trim()
            : AppConstants.msgUnknownEmployee;
        throw DuplicatePhoneException(
          '${AppConstants.msgDuplicateAdminPrefix}$displayOwner',
        );
      }
      throw error;
    });
  }

  /// Archives a customer without deleting it or releasing its `phone_registry`
  /// entry, relationships, follow-ups, or activity timeline. Idempotent when
  /// already archived.
  Future<void> archiveCustomer({
    required Customer customer,
    required String actorId,
    required String actorName,
    String? reason,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);
    final cleanReason = normalizeOptionalText(
      reason,
      AppConstants.maxShortNoteLength,
    );

    final actorRef = _usersCol.doc(actorId.trim());
    final customerRef = _customersCol.doc(customer.id);

    await _firestore.runTransaction((transaction) async {
      final actorSnap = await transaction.get(actorRef);
      if (!actorSnap.exists) {
        throw const FormatException(AppConstants.msgAccountDisabled);
      }
      final actor = AppUser.fromFirestore(actorSnap);
      if (!actor.isActive) {
        throw const FormatException(AppConstants.msgAccountDisabled);
      }

      final snap = await transaction.get(customerRef);
      if (!snap.exists) {
        throw const FormatException(AppConstants.msgCustomerNotFound);
      }
      final current = Customer.fromFirestore(snap);

      if (actor.companyId != current.companyId ||
          (!actor.isAdmin && current.salesId != actor.uid)) {
        throw const FormatException(AppConstants.msgArchivePermissionDenied);
      }
      if (current.isArchived) return; // Idempotent no-op

      transaction.update(customerRef, {
        'isArchived': true,
        'archivedAt': FieldValue.serverTimestamp(),
        'archivedBy': actorId.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final actRef = _activitiesCol(current.id).doc();
      transaction.set(
        actRef,
        _makeActivity(
          id: actRef.id,
          companyId: current.companyId,
          customerId: current.id,
          type: AppConstants.activityArchived,
          actorId: actorId,
          actorName: actorName,
          summary: cleanReason != null
              ? 'تمت أرشفة العميل - السبب: $cleanReason'
              : 'تمت أرشفة العميل',
          oldValue: 'نشط',
          newValue: 'مؤرشف',
        ).toCreateMap(),
      );
    });
  }

  /// Restores an archived customer back to active status. Idempotent when
  /// already active.
  Future<void> restoreCustomer({
    required Customer customer,
    required String actorId,
    required String actorName,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);

    final actorRef = _usersCol.doc(actorId.trim());
    final customerRef = _customersCol.doc(customer.id);

    await _firestore.runTransaction((transaction) async {
      final actorSnap = await transaction.get(actorRef);
      if (!actorSnap.exists) {
        throw const FormatException(AppConstants.msgAccountDisabled);
      }
      final actor = AppUser.fromFirestore(actorSnap);
      if (!actor.isActive) {
        throw const FormatException(AppConstants.msgAccountDisabled);
      }

      final snap = await transaction.get(customerRef);
      if (!snap.exists) {
        throw const FormatException(AppConstants.msgCustomerNotFound);
      }
      final current = Customer.fromFirestore(snap);

      if (actor.companyId != current.companyId ||
          (!actor.isAdmin && current.salesId != actor.uid)) {
        throw const FormatException(AppConstants.msgArchivePermissionDenied);
      }
      if (!current.isArchived) return; // Idempotent no-op

      transaction.update(customerRef, {
        'isArchived': false,
        'archivedAt': FieldValue.delete(),
        'archivedBy': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final actRef = _activitiesCol(current.id).doc();
      transaction.set(
        actRef,
        _makeActivity(
          id: actRef.id,
          companyId: current.companyId,
          customerId: current.id,
          type: AppConstants.activityRestored,
          actorId: actorId,
          actorName: actorName,
          summary: 'تم استرجاع العميل من الأرشيف',
          oldValue: 'مؤرشف',
          newValue: 'نشط',
        ).toCreateMap(),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Follow-ups
  // ---------------------------------------------------------------------------

  Future<void> scheduleFollowUp({
    required Customer customer,
    required DateTime nextFollowUpAt,
    required String followUpType,
    String? followUpNote,
    required String actorId,
    required String actorName,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);
    final cleanType = validateFollowUpType(followUpType);
    if (cleanType == null) {
      throw const FormatException(AppConstants.msgInvalidFollowUpType);
    }
    final cleanNote = normalizeOptionalText(
      followUpNote,
      AppConstants.maxShortNoteLength,
    );

    final customerRef = _customersCol.doc(customer.id);
    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(customerRef);
      if (!snap.exists) {
        throw const FormatException(AppConstants.msgCustomerNotFound);
      }
      final current = Customer.fromFirestore(snap);

      transaction.update(customerRef, {
        'nextFollowUpAt': Timestamp.fromDate(nextFollowUpAt),
        'followUpType': cleanType,
        'followUpNote': cleanNote ?? FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final actRef = _activitiesCol(current.id).doc();
      final newDateStr = _formatFollowUpDate(nextFollowUpAt);
      final newTypeLabel = AppConstants.followUpTypeLabel(cleanType);
      final oldValue = current.nextFollowUpAt != null
          ? '${current.followUpType != null ? "${AppConstants.followUpTypeLabel(current.followUpType!)} • " : ""}${_formatFollowUpDate(current.nextFollowUpAt!)}'
          : null;
      final noteSuffix = cleanNote != null ? ' - $cleanNote' : '';
      final prefix = current.hasFollowUp
          ? 'تم تعديل موعد المتابعة إلى'
          : 'تمت جدولة متابعة';

      transaction.set(
        actRef,
        _makeActivity(
          id: actRef.id,
          companyId: current.companyId,
          customerId: current.id,
          type: AppConstants.activityFollowUpScheduled,
          actorId: actorId,
          actorName: actorName,
          summary: '$prefix ($newTypeLabel) في $newDateStr$noteSuffix',
          oldValue: oldValue,
          newValue: '$newTypeLabel • $newDateStr',
        ).toCreateMap(),
      );
    });
  }

  Future<void> completeFollowUp({
    required Customer customer,
    String? completionNote,
    required String actorId,
    required String actorName,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);
    final cleanNote = normalizeOptionalText(
      completionNote,
      AppConstants.maxShortNoteLength,
    );

    final customerRef = _customersCol.doc(customer.id);
    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(customerRef);
      if (!snap.exists) {
        throw const FormatException(AppConstants.msgCustomerNotFound);
      }
      final current = Customer.fromFirestore(snap);
      if (!current.hasFollowUp) {
        throw const FormatException(AppConstants.msgNoFollowUpScheduled);
      }

      transaction.update(customerRef, {
        'nextFollowUpAt': FieldValue.delete(),
        'followUpType': FieldValue.delete(),
        'followUpNote': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final prevTypeLabel = current.followUpType != null
          ? AppConstants.followUpTypeLabel(current.followUpType!)
          : 'متابعة';
      final prevDateStr = _formatFollowUpDate(current.nextFollowUpAt!);
      final noteSuffix = cleanNote != null ? ' - $cleanNote' : '';

      final actRef = _activitiesCol(current.id).doc();
      transaction.set(
        actRef,
        _makeActivity(
          id: actRef.id,
          companyId: current.companyId,
          customerId: current.id,
          type: AppConstants.activityFollowUpCompleted,
          actorId: actorId,
          actorName: actorName,
          summary: 'تم إتمام المتابعة ($prevTypeLabel)$noteSuffix',
          oldValue: '$prevTypeLabel • $prevDateStr',
        ).toCreateMap(),
      );
    });
  }

  Future<void> clearFollowUp({
    required Customer customer,
    required String actorId,
    required String actorName,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);

    final customerRef = _customersCol.doc(customer.id);
    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(customerRef);
      if (!snap.exists) {
        throw const FormatException(AppConstants.msgCustomerNotFound);
      }
      final current = Customer.fromFirestore(snap);

      transaction.update(customerRef, {
        'nextFollowUpAt': FieldValue.delete(),
        'followUpType': FieldValue.delete(),
        'followUpNote': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final oldValue = current.nextFollowUpAt != null
          ? '${current.followUpType != null ? "${AppConstants.followUpTypeLabel(current.followUpType!)} • " : ""}${_formatFollowUpDate(current.nextFollowUpAt!)}'
          : null;

      final actRef = _activitiesCol(current.id).doc();
      transaction.set(
        actRef,
        _makeActivity(
          id: actRef.id,
          companyId: current.companyId,
          customerId: current.id,
          type: AppConstants.activityFollowUpCleared,
          actorId: actorId,
          actorName: actorName,
          summary: 'تم إلغاء المتابعة المجدولة',
          oldValue: oldValue,
        ).toCreateMap(),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Activity Timeline (Manual Entry)
  // ---------------------------------------------------------------------------

  static const List<String> _allowedLoggableActivityTypes = [
    ...AppConstants.manualActivityTypes,
    AppConstants.activityCallAttempt,
    AppConstants.activityWhatsappAttempt,
  ];

  Future<void> addManualActivity({
    required Customer customer,
    required String type,
    required String summary,
    required String actorId,
    required String actorName,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);
    if (!_allowedLoggableActivityTypes.contains(type)) {
      throw const FormatException(AppConstants.msgInvalidActivityType);
    }
    final cleanSummary = summary.trim();
    if (cleanSummary.isEmpty) {
      throw const FormatException(AppConstants.msgInvalidActivitySummary);
    }
    if (cleanSummary.length > AppConstants.maxActivitySummaryLength) {
      throw const FormatException(AppConstants.msgTextTooLong);
    }

    final customerRef = _customersCol.doc(customer.id);
    final shouldCheckFirstContact = confirmedContactActivityTypes.contains(type);

    await _firestore.runTransaction((transaction) async {
      final customerSnap = await transaction.get(customerRef);
      if (!customerSnap.exists) {
        throw const FormatException(AppConstants.msgCustomerNotFound);
      }
      final liveCustomer = Customer.fromFirestore(customerSnap);

      if (shouldCheckFirstContact &&
          shouldStampFirstContactOnActivity(
            liveCustomer: liveCustomer,
            activityType: type,
          )) {
        transaction.update(customerRef, {
          'firstContactedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      final actRef = _activitiesCol(liveCustomer.id).doc();
      final activity = _makeActivity(
        id: actRef.id,
        companyId: liveCustomer.companyId,
        customerId: liveCustomer.id,
        type: type,
        actorId: actorId,
        actorName: actorName,
        summary: cleanSummary,
      );
      transaction.set(actRef, activity.toCreateMap());
    });
  }

  // ---------------------------------------------------------------------------
  // Lead Reassign (Admin-only, single & safe-chunked bulk)
  // ---------------------------------------------------------------------------

  String _userDisplayName(AppUser? user, {String? fallback}) {
    if (user != null) {
      if (user.name.trim().isNotEmpty) return user.name.trim();
      if (user.email.trim().isNotEmpty) return user.email.trim();
    }
    if (fallback != null && fallback.trim().isNotEmpty) {
      return fallback.trim();
    }
    return AppConstants.msgUnknownEmployee;
  }

  bool _isValidReassignTarget(AppUser user, String expectedCompanyId) {
    return user.isActive &&
        user.companyId.isNotEmpty &&
        user.companyId == expectedCompanyId &&
        (user.isSales || user.isAdmin);
  }

  Future<void> reassignCustomer({
    required Customer customer,
    required String newSalesId,
    required String newSalesName,
    required String actorId,
    required String actorName,
    String? note,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);
    final trimmedTargetId = newSalesId.trim();
    if (trimmedTargetId.isEmpty) {
      throw const FormatException(AppConstants.msgInvalidTargetSales);
    }
    final cleanNote = normalizeOptionalText(
      note,
      AppConstants.maxShortNoteLength,
    );

    final targetUserRef = _usersCol.doc(trimmedTargetId);
    final customerRef = _customersCol.doc(customer.id);

    String? notifCompanyId;
    String? notifCustomerId;
    String? notifCustomerName;
    int? notifUpdatedAtMs;

    await _firestore.runTransaction((transaction) async {
      // Reset on retry attempts ([SEC-16]).
      notifCompanyId = null;
      notifCustomerId = null;
      notifCustomerName = null;
      notifUpdatedAtMs = null;

      // 1. Verify target user exists, is active, and matches company
      final targetSnap = await transaction.get(targetUserRef);
      if (!targetSnap.exists) {
        throw const FormatException(AppConstants.msgInvalidTargetSales);
      }
      final targetUser = AppUser.fromFirestore(targetSnap);

      // 2. Read live customer
      final customerSnap = await transaction.get(customerRef);
      if (!customerSnap.exists) {
        throw const FormatException(AppConstants.msgCustomerNotFound);
      }
      final current = Customer.fromFirestore(customerSnap);

      if (!_isValidReassignTarget(targetUser, current.companyId)) {
        throw const FormatException(AppConstants.msgInvalidTargetSales);
      }
      if (current.salesId == trimmedTargetId) {
        throw const FormatException(AppConstants.msgSameSalesOwner);
      }

      notifCompanyId = current.companyId;
      notifCustomerId = current.id;
      notifCustomerName = current.name;
      notifUpdatedAtMs = current.updatedAt.millisecondsSinceEpoch;

      // 3. Best-effort old owner display name
      AppUser? oldUser;
      if (current.salesId.isNotEmpty) {
        final oldSnap = await transaction.get(_usersCol.doc(current.salesId));
        if (oldSnap.exists) {
          oldUser = AppUser.fromFirestore(oldSnap);
        }
      }

      // 4. [SEC-11]: Resolve normalized phone & read registry before writing
      final norm = resolveRegistryPhone(current);
      final canSyncRegistry = norm != null &&
          norm.isNotEmpty &&
          current.phoneNormalized == norm;
      DocumentReference<Map<String, dynamic>>? registryRef;
      DocumentSnapshot<Map<String, dynamic>>? registrySnap;
      if (canSyncRegistry) {
        registryRef = _registryCol.doc('${current.companyId}_$norm');
        registrySnap = await transaction.get(registryRef);
      }

      // 5. Update customer owner
      transaction.update(customerRef, {
        'salesId': trimmedTargetId,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // 6. Sync or backfill phone_registry (never write '${companyId}_')
      if (canSyncRegistry && registryRef != null && registrySnap != null) {
        if (registrySnap.exists) {
          transaction.update(registryRef, {'salesId': trimmedTargetId});
        } else {
          transaction.set(registryRef, {
            'companyId': current.companyId,
            'phoneNormalized': norm,
            'customerId': current.id,
            'salesId': trimmedTargetId,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      }

      // 7. Log immutable reassigned activity
      final oldDisplay = _userDisplayName(oldUser);
      final newDisplay = _userDisplayName(targetUser, fallback: newSalesName);
      final noteSuffix = cleanNote != null ? ' - $cleanNote' : '';
      final actRef = _activitiesCol(current.id).doc();
      transaction.set(
        actRef,
        _makeActivity(
          id: actRef.id,
          companyId: current.companyId,
          customerId: current.id,
          type: AppConstants.activityReassigned,
          actorId: actorId,
          actorName: actorName,
          summary: 'تم نقل العميل من "$oldDisplay" إلى "$newDisplay"$noteSuffix',
          oldValue: oldDisplay,
          newValue: newDisplay,
        ).toCreateMap(),
      );
    });

    // Best-effort deterministic notification after commit (skip self-reassign).
    if (_notificationRepository != null &&
        trimmedTargetId != actorId.trim() &&
        notifCompanyId != null &&
        notifCustomerId != null &&
        notifUpdatedAtMs != null) {
      try {
        await _notificationRepository.createReassignedNotification(
          companyId: notifCompanyId!,
          recipientId: trimmedTargetId,
          customerId: notifCustomerId!,
          customerName: notifCustomerName ?? '',
          updatedAtMs: notifUpdatedAtMs!,
          actorName: _cleanActorName(actorName),
          note: cleanNote,
        );
      } catch (_) {
        // Non-fatal: reassignment transaction already committed.
      }
    }
  }

  /// Bulk reassigns leads in chunks of [AppConstants.maxBulkReassignBatchSize]
  /// (`8`) to stay safely under Firestore Security Rules' 20-call uncached
  /// lookup cap ([SEC-08]). Handles missing/invalid legacy `phone_registry`
  /// docs gracefully ([SEC-11]) and reports partial outcomes accurately.
  Future<BulkReassignResult> reassignCustomersBulk({
    required List<Customer> customers,
    required String newSalesId,
    required String newSalesName,
    required String actorId,
    required String actorName,
    String? note,
  }) async {
    _validateActor(actorId: actorId, actorName: actorName);
    final trimmedTargetId = newSalesId.trim();
    if (trimmedTargetId.isEmpty) {
      throw const FormatException(AppConstants.msgInvalidTargetSales);
    }
    final cleanNote = normalizeOptionalText(
      note,
      AppConstants.maxShortNoteLength,
    );

    // Deduplicate customers by ID while preserving order
    final uniqueById = <String, Customer>{};
    for (final c in customers) {
      if (c.id.trim().isNotEmpty) {
        uniqueById.putIfAbsent(c.id, () => c);
      }
    }
    if (uniqueById.isEmpty) {
      return const BulkReassignResult(
        succeededCount: 0,
        failedCustomerIds: [],
      );
    }

    // Validate target user once
    final targetSnap = await _usersCol.doc(trimmedTargetId).get();
    if (!targetSnap.exists) {
      throw const FormatException(AppConstants.msgInvalidTargetSales);
    }
    final targetUser = AppUser.fromFirestore(targetSnap);
    if (!targetUser.isActive ||
        targetUser.companyId.isEmpty ||
        !(targetUser.isSales || targetUser.isAdmin)) {
      throw const FormatException(AppConstants.msgInvalidTargetSales);
    }
    final targetDisplay = _userDisplayName(targetUser, fallback: newSalesName);

    var succeededCount = 0;
    var skippedAlreadyOwnedCount = 0;
    var registrySkippedInvalidPhoneCount = 0;
    final failedCustomerIds = <String>[];
    Object? lastError;

    // Pre-read live customer docs in parallel
    final customerEntries = uniqueById.values.toList();
    final liveSnaps = await Future.wait(
      customerEntries.map((c) => _customersCol.doc(c.id).get()),
    );

    final eligible = <Customer>[];
    final oldOwnerIds = <String>{};
    for (var i = 0; i < customerEntries.length; i++) {
      final input = customerEntries[i];
      final snap = liveSnaps[i];
      if (!snap.exists) {
        failedCustomerIds.add(input.id);
        lastError ??= const FormatException(AppConstants.msgCustomerNotFound);
        continue;
      }
      final live = Customer.fromFirestore(snap);
      if (live.companyId != targetUser.companyId) {
        failedCustomerIds.add(live.id);
        lastError ??= const FormatException(AppConstants.msgInvalidTargetSales);
        continue;
      }
      if (live.salesId == trimmedTargetId) {
        skippedAlreadyOwnedCount++;
        continue;
      }
      eligible.add(live);
      if (live.salesId.isNotEmpty) oldOwnerIds.add(live.salesId);
    }

    // Resolve old owner names once per unique UID
    final ownerNames = <String, String>{};
    await Future.wait(
      oldOwnerIds.map((uid) async {
        final name = await resolveSalesName(uid);
        ownerNames[uid] = (name != null && name.trim().isNotEmpty)
            ? name.trim()
            : AppConstants.msgUnknownEmployee;
      }),
    );

    // Chunk into safe batches of AppConstants.maxBulkReassignBatchSize (8)
    final chunks = chunkList(eligible, AppConstants.maxBulkReassignBatchSize);
    final reassignedPayloads = <ReassignedNotificationPayload>[];
    for (var chunkIndex = 0; chunkIndex < chunks.length; chunkIndex++) {
      final chunk = chunks[chunkIndex];
      try {
        final registryRefs = <String, DocumentReference<Map<String, dynamic>>>{};
        final registryNorms = <String, String>{};
        var chunkRegistrySkipped = 0;

        for (final c in chunk) {
          final norm = resolveRegistryPhone(c);
          if (norm != null &&
              norm.isNotEmpty &&
              c.phoneNormalized == norm) {
            registryNorms[c.id] = norm;
            registryRefs[c.id] = _registryCol.doc('${c.companyId}_$norm');
          } else {
            chunkRegistrySkipped++;
          }
        }

        final registryExistsByCustomer = <String, bool>{};
        await Future.wait(
          registryRefs.entries.map((entry) async {
            final snap = await entry.value.get();
            registryExistsByCustomer[entry.key] = snap.exists;
          }),
        );

        final batch = _firestore.batch();
        for (final c in chunk) {
          final customerRef = _customersCol.doc(c.id);
          batch.update(customerRef, {
            'salesId': trimmedTargetId,
            'updatedAt': FieldValue.serverTimestamp(),
          });

          final registryRef = registryRefs[c.id];
          final norm = registryNorms[c.id];
          if (registryRef != null && norm != null) {
            if (registryExistsByCustomer[c.id] == true) {
              batch.update(registryRef, {'salesId': trimmedTargetId});
            } else {
              batch.set(registryRef, {
                'companyId': c.companyId,
                'phoneNormalized': norm,
                'customerId': c.id,
                'salesId': trimmedTargetId,
                'createdAt': FieldValue.serverTimestamp(),
              });
            }
          }

          final oldDisplay =
              ownerNames[c.salesId] ?? AppConstants.msgUnknownEmployee;
          final noteSuffix = cleanNote != null ? ' - $cleanNote' : '';
          final actRef = _activitiesCol(c.id).doc();
          batch.set(
            actRef,
            _makeActivity(
              id: actRef.id,
              companyId: c.companyId,
              customerId: c.id,
              type: AppConstants.activityReassigned,
              actorId: actorId,
              actorName: actorName,
              summary:
                  'تم نقل العميل من "$oldDisplay" إلى "$targetDisplay"$noteSuffix',
              oldValue: oldDisplay,
              newValue: targetDisplay,
            ).toCreateMap(),
          );
        }

        await batch.commit();
        succeededCount += chunk.length;
        registrySkippedInvalidPhoneCount += chunkRegistrySkipped;
        if (trimmedTargetId != actorId.trim()) {
          final cleanedActor = _cleanActorName(actorName);
          for (final c in chunk) {
            reassignedPayloads.add(
              ReassignedNotificationPayload(
                companyId: c.companyId,
                recipientId: trimmedTargetId,
                customerId: c.id,
                customerName: c.name,
                updatedAtMs: c.updatedAt.millisecondsSinceEpoch,
                actorName: cleanedActor,
                note: cleanNote,
              ),
            );
          }
        }
      } catch (e) {
        lastError = e;
        failedCustomerIds.addAll(chunk.map((c) => c.id));
        if (e is FirebaseException &&
            (e.code == 'permission-denied' || e.code == 'unauthenticated')) {
          for (var j = chunkIndex + 1; j < chunks.length; j++) {
            failedCustomerIds.addAll(chunks[j].map((c) => c.id));
          }
          break;
        }
      }
    }

    // Best-effort separate chunked batch for reassigned notifications so we
    // never consume the 20-lookup rules cap of the reassign batches.
    var notificationFailureCount = 0;
    if (_notificationRepository != null && reassignedPayloads.isNotEmpty) {
      try {
        notificationFailureCount =
            await _notificationRepository.createReassignedNotificationsBulk(
          items: reassignedPayloads,
        );
      } catch (_) {
        notificationFailureCount = reassignedPayloads.length;
      }
    }

    return BulkReassignResult(
      succeededCount: succeededCount,
      failedCustomerIds: failedCustomerIds,
      lastError: lastError,
      skippedAlreadyOwnedCount: skippedAlreadyOwnedCount,
      registrySkippedInvalidPhoneCount: registrySkippedInvalidPhoneCount,
      notificationFailureCount: notificationFailureCount,
    );
  }

  /// Resolves the human-readable sales name from `users/{salesId}`.
  /// Falls back to email if `name` is empty; returns null if unreadable/missing.
  Future<String?> resolveSalesName(String salesId) async {
    if (salesId.trim().isEmpty) return null;
    try {
      final doc = await _usersCol.doc(salesId.trim()).get();
      if (doc.exists) {
        final data = doc.data();
        final name = data?['name'];
        if (name is String && name.trim().isNotEmpty) return name.trim();
        final email = data?['email'];
        if (email is String && email.trim().isNotEmpty) return email.trim();
      }
    } catch (_) {}
    return null;
  }
}

final customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  return CustomerRepository(
    notificationRepository: ref.watch(notificationRepositoryProvider),
  );
});

/// Riverpod stream provider for Sales customers
final salesCustomersProvider =
    StreamProvider.autoDispose<List<Customer>>((ref) {
  final user = ref.watch(currentUserProfileProvider).value;
  if (user == null || !user.isActive || !user.isSales) {
    return const Stream.empty();
  }

  final repo = ref.watch(customerRepositoryProvider);
  return repo.watchCustomersForSales(
    companyId: user.companyId,
    salesId: user.uid,
  );
});

/// Riverpod stream provider for Admin all customers
final adminCustomersProvider =
    StreamProvider.autoDispose<List<Customer>>((ref) {
  final user = ref.watch(currentUserProfileProvider).value;
  if (user == null || !user.isActive || !user.isAdmin) {
    return const Stream.empty();
  }

  final repo = ref.watch(customerRepositoryProvider);
  return repo.watchAllCustomersForAdmin(user.companyId);
});

/// Live Riverpod stream provider for a single customer by ID.
final customerByIdProvider =
    StreamProvider.autoDispose.family<Customer?, String>((ref, customerId) {
  final user = ref.watch(currentUserProfileProvider).value;
  if (user == null || !user.isActive || customerId.trim().isEmpty) {
    return Stream.value(null);
  }
  return ref.watch(customerRepositoryProvider).watchCustomerById(customerId);
});

/// Live Riverpod stream provider for a customer's activity timeline.
final customerActivitiesProvider = StreamProvider.autoDispose
    .family<List<CustomerActivity>, String>((ref, customerId) {
  final user = ref.watch(currentUserProfileProvider).value;
  if (user == null ||
      !user.isActive ||
      user.companyId.isEmpty ||
      customerId.trim().isEmpty) {
    return Stream.value(const []);
  }
  return ref.watch(customerRepositoryProvider).watchActivities(
        customerId: customerId,
        companyId: user.companyId,
      );
});
