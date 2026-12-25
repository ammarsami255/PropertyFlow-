import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../auth/data/auth_repository.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/domain/customer_model.dart';
import '../domain/app_notification_model.dart';

class ReassignedNotificationPayload {
  final String companyId;
  final String recipientId;
  final String customerId;
  final String customerName;
  final int updatedAtMs;
  final String actorName;
  final String? note;

  const ReassignedNotificationPayload({
    required this.companyId,
    required this.recipientId,
    required this.customerId,
    required this.customerName,
    required this.updatedAtMs,
    required this.actorName,
    this.note,
  });
}

class NotificationRepository {
  static const int maxBatchSize = 400;

  final FirebaseFirestore _firestore;

  NotificationRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _notificationsCol =>
      _firestore.collection(AppConstants.colNotifications);

  // ---------------------------------------------------------------------------
  // Pure helpers (exposed for deterministic unit testing)
  // ---------------------------------------------------------------------------

  @visibleForTesting
  static String clampText(String text, int maxLength) {
    final trimmed = text.trim();
    if (trimmed.length <= maxLength) return trimmed;
    return trimmed.substring(0, maxLength);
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

  static String _formatDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }

  static int _compareDesc(AppNotification a, AppNotification b) {
    final cmp = b.createdAt.compareTo(a.createdAt);
    if (cmp != 0) return cmp;
    return b.id.compareTo(a.id);
  }

  static AppNotification _buildReassignedNotification(
    ReassignedNotificationPayload payload,
  ) {
    final safeCustomerName = payload.customerName.trim().isNotEmpty
        ? payload.customerName.trim()
        : 'عميل';
    final safeActorName = payload.actorName.trim().isNotEmpty
        ? payload.actorName.trim()
        : AppConstants.roleLabel(AppConstants.roleAdmin);
    final cleanNote = payload.note?.trim();
    final noteSuffix =
        (cleanNote != null && cleanNote.isNotEmpty) ? ' - $cleanNote' : '';

    final id = AppNotification.buildReassignedId(
      recipientId: payload.recipientId,
      customerId: payload.customerId,
      updatedAtMs: payload.updatedAtMs,
    );

    return AppNotification(
      id: id,
      companyId: payload.companyId.trim(),
      recipientId: payload.recipientId.trim(),
      type: AppConstants.notifReassigned,
      customerId: payload.customerId.trim(),
      title: clampText(
        'تم نقل عميل إليك: $safeCustomerName',
        AppConstants.maxNotificationTitleLength,
      ),
      body: clampText(
        'قام $safeActorName بنقل العميل "$safeCustomerName" إليك$noteSuffix',
        AppConstants.maxNotificationBodyLength,
      ),
      isRead: false,
      isDismissed: false,
      readAt: null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(payload.updatedAtMs),
      isDerived: false,
    );
  }

  /// Derives approaching (within [approachingWindow]) and overdue follow-up
  /// notifications from an already-loaded customer stream without any writes.
  ///
  /// Strictly scoped to leads owned by [recipientId] that are active,
  /// non-archived, and not `closed`/`lost`.
  static List<AppNotification> deriveFollowUpNotifications({
    required List<Customer> customers,
    required String recipientId,
    required DateTime now,
    Duration approachingWindow = const Duration(hours: 24),
  }) {
    final trimmedRecipient = recipientId.trim();
    if (trimmedRecipient.isEmpty) return const [];

    final windowEnd = now.add(approachingWindow);
    final derived = <AppNotification>[];
    final seenIds = <String>{};

    for (final customer in customers) {
      if (customer.salesId != trimmedRecipient) continue;
      if (customer.isArchived) continue;
      if (customer.status == AppConstants.statusClosed ||
          customer.status == AppConstants.statusLost) {
        continue;
      }
      final due = customer.nextFollowUpAt;
      if (due == null) continue;

      final String type;
      final String titlePrefix;
      final String timingPhrase;
      if (due.isBefore(now)) {
        type = AppConstants.notifFollowUpOverdue;
        titlePrefix = 'متابعة متأخرة';
        timingPhrase = 'كان موعدها';
      } else if (!due.isAfter(windowEnd)) {
        type = AppConstants.notifFollowUpApproaching;
        titlePrefix = 'متابعة قادمة';
        timingPhrase = 'مستحقة في';
      } else {
        continue;
      }

      final id = AppNotification.buildFollowUpId(
        type: type,
        recipientId: trimmedRecipient,
        customerId: customer.id,
        nextFollowUpAtMs: due.millisecondsSinceEpoch,
      );
      if (!seenIds.add(id)) continue;

      final safeCustomerName =
          customer.name.trim().isNotEmpty ? customer.name.trim() : 'عميل';
      final followUpType = customer.followUpType;
      final typeLabel = (followUpType != null &&
              AppConstants.allFollowUpTypes.contains(followUpType))
          ? AppConstants.followUpTypeLabel(followUpType)
          : 'متابعة';
      final formattedDue = _formatDateTime(due);
      final cleanNote = customer.followUpNote?.trim();
      final noteSuffix =
          (cleanNote != null && cleanNote.isNotEmpty) ? ' - $cleanNote' : '';

      derived.add(
        AppNotification(
          id: id,
          companyId: customer.companyId,
          recipientId: trimmedRecipient,
          type: type,
          customerId: customer.id,
          title: clampText(
            '$titlePrefix: $safeCustomerName',
            AppConstants.maxNotificationTitleLength,
          ),
          body: clampText(
            '$typeLabel $timingPhrase $formattedDue$noteSuffix',
            AppConstants.maxNotificationBodyLength,
          ),
          isRead: false,
          isDismissed: false,
          readAt: null,
          createdAt: due,
          isDerived: true,
        ),
      );
    }

    derived.sort(_compareDesc);
    return derived;
  }

  /// Merges persisted Firestore notifications with derived follow-ups.
  ///
  /// - Persisted docs take precedence by deterministic ID.
  /// - Any persisted doc with `isDismissed == true` is hidden and suppresses
  ///   the matching derived follow-up across restarts.
  /// - Sorted descending by `createdAt` (tie-break `id` desc).
  static List<AppNotification> mergeNotifications({
    required List<AppNotification> persisted,
    required List<AppNotification> derived,
  }) {
    final persistedById = <String, AppNotification>{};
    for (final item in persisted) {
      if (item.id.trim().isEmpty) continue;
      persistedById[item.id] = item;
    }

    final merged = <AppNotification>[];
    for (final item in persistedById.values) {
      if (!item.isDismissed) {
        merged.add(item);
      }
    }

    final seenDerivedIds = <String>{};
    for (final item in derived) {
      if (item.id.trim().isEmpty) continue;
      if (persistedById.containsKey(item.id)) continue;
      if (!seenDerivedIds.add(item.id)) continue;
      merged.add(item);
    }

    merged.sort(_compareDesc);
    return merged;
  }

  // ---------------------------------------------------------------------------
  // Firestore Streams & Writes
  // ---------------------------------------------------------------------------

  /// Streams persisted notifications for [recipientId] within [companyId].
  /// Intentionally omits `.orderBy(...)` and sorts client-side so zero
  /// composite indexes are required.
  Stream<List<AppNotification>> watchUserNotifications({
    required String companyId,
    required String recipientId,
  }) {
    final trimmedCompanyId = companyId.trim();
    final trimmedRecipientId = recipientId.trim();
    if (trimmedCompanyId.isEmpty || trimmedRecipientId.isEmpty) {
      return Stream.value(const []);
    }

    return _notificationsCol
        .where('companyId', isEqualTo: trimmedCompanyId)
        .where('recipientId', isEqualTo: trimmedRecipientId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => AppNotification.fromFirestore(doc))
          .toList();
      list.sort(_compareDesc);
      return list;
    });
  }

  /// Creates a single deterministic `reassigned` notification.
  Future<void> createReassignedNotification({
    required String companyId,
    required String recipientId,
    required String customerId,
    required String customerName,
    required int updatedAtMs,
    required String actorName,
    String? note,
  }) async {
    final notif = _buildReassignedNotification(
      ReassignedNotificationPayload(
        companyId: companyId,
        recipientId: recipientId,
        customerId: customerId,
        customerName: customerName,
        updatedAtMs: updatedAtMs,
        actorName: actorName,
        note: note,
      ),
    );
    await _notificationsCol.doc(notif.id).set(notif.toCreateMap());
  }

  /// Writes deterministic `reassigned` notifications in chunks of
  /// [maxBatchSize] (400), continuing best-effort across chunks and returning
  /// the number of notifications that failed to persist.
  Future<int> createReassignedNotificationsBulk({
    required List<ReassignedNotificationPayload> items,
  }) async {
    if (items.isEmpty) return 0;

    final uniqueById = <String, AppNotification>{};
    for (final item in items) {
      if (item.companyId.trim().isEmpty ||
          item.recipientId.trim().isEmpty ||
          item.customerId.trim().isEmpty) {
        continue;
      }
      final notif = _buildReassignedNotification(item);
      uniqueById.putIfAbsent(notif.id, () => notif);
    }
    if (uniqueById.isEmpty) return 0;

    var failedCount = 0;
    final chunks = chunkList(uniqueById.values.toList(), maxBatchSize);
    for (final chunk in chunks) {
      try {
        final batch = _firestore.batch();
        for (final notif in chunk) {
          batch.set(_notificationsCol.doc(notif.id), notif.toCreateMap());
        }
        await batch.commit();
      } catch (_) {
        failedCount += chunk.length;
      }
    }
    return failedCount;
  }

  AppNotification _buildReceipt(
    AppNotification notification, {
    required String companyId,
    required String recipientId,
    required bool isDismissed,
  }) {
    final safeTitle = notification.title.trim().isNotEmpty
        ? notification.title.trim()
        : AppConstants.notificationTypeLabel(notification.type);
    final safeBody = notification.body.trim().isNotEmpty
        ? notification.body.trim()
        : safeTitle;
    return AppNotification(
      id: notification.id,
      companyId: companyId.trim(),
      recipientId: recipientId.trim(),
      type: AppConstants.allNotificationTypes.contains(notification.type)
          ? notification.type
          : AppConstants.notifFollowUpApproaching,
      customerId: notification.customerId.trim(),
      title: clampText(safeTitle, AppConstants.maxNotificationTitleLength),
      body: clampText(safeBody, AppConstants.maxNotificationBodyLength),
      isRead: true,
      isDismissed: isDismissed,
      createdAt: notification.createdAt,
      isDerived: false,
    );
  }

  /// Marks a single notification as read (persisting a receipt doc if derived).
  Future<void> markAsRead({
    required AppNotification notification,
    required String companyId,
    required String recipientId,
  }) async {
    if (notification.isRead || notification.isDismissed) return;
    final docRef = _notificationsCol.doc(notification.id);
    if (notification.isDerived) {
      final receipt = _buildReceipt(
        notification,
        companyId: companyId,
        recipientId: recipientId,
        isDismissed: false,
      );
      await docRef.set(receipt.toCreateMap());
    } else {
      await docRef.update({
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
      });
    }
  }

  /// Marks a single notification as dismissed + read (persisting a receipt doc
  /// if derived so it remains hidden across app restarts).
  Future<void> dismissNotification({
    required AppNotification notification,
    required String companyId,
    required String recipientId,
  }) async {
    if (notification.isDismissed) return;
    final docRef = _notificationsCol.doc(notification.id);
    if (notification.isDerived) {
      final receipt = _buildReceipt(
        notification,
        companyId: companyId,
        recipientId: recipientId,
        isDismissed: true,
      );
      await docRef.set(receipt.toCreateMap());
    } else if (notification.isRead) {
      await docRef.update({
        'isRead': true,
        'isDismissed': true,
      });
    } else {
      await docRef.update({
        'isRead': true,
        'isDismissed': true,
        'readAt': FieldValue.serverTimestamp(),
      });
    }
  }

  /// Marks all unread notifications as read in chunks of [maxBatchSize] (400),
  /// skipping any already-read or dismissed items.
  Future<void> markAllAsRead({
    required List<AppNotification> unread,
    required String companyId,
    required String recipientId,
  }) async {
    final uniqueTargets = <String, AppNotification>{};
    for (final item in unread) {
      if (item.isRead || item.isDismissed || item.id.trim().isEmpty) continue;
      uniqueTargets.putIfAbsent(item.id, () => item);
    }
    if (uniqueTargets.isEmpty) return;

    final chunks = chunkList(uniqueTargets.values.toList(), maxBatchSize);
    for (final chunk in chunks) {
      final batch = _firestore.batch();
      for (final notification in chunk) {
        final docRef = _notificationsCol.doc(notification.id);
        if (notification.isDerived) {
          final receipt = _buildReceipt(
            notification,
            companyId: companyId,
            recipientId: recipientId,
            isDismissed: false,
          );
          batch.set(docRef, receipt.toCreateMap());
        } else {
          batch.update(docRef, {
            'isRead': true,
            'readAt': FieldValue.serverTimestamp(),
          });
        }
      }
      await batch.commit();
    }
  }
}

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  return NotificationRepository();
});

/// Overridable clock provider for deterministic follow-up derivation tests.
final notificationNowProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// Stream of persisted notifications for the signed-in active user.
final rawNotificationsProvider =
    StreamProvider.autoDispose<List<AppNotification>>((ref) {
  final user = ref.watch(currentUserProfileProvider).valueOrNull;
  if (user == null ||
      !user.isActive ||
      user.companyId.trim().isEmpty ||
      user.uid.trim().isEmpty) {
    return Stream.value(const []);
  }
  return ref.watch(notificationRepositoryProvider).watchUserNotifications(
        companyId: user.companyId,
        recipientId: user.uid,
      );
});

/// Combined persisted + client-derived follow-up notifications reusing the
/// already-loaded customer stream (zero extra customer reads, zero writes).
final mergedNotificationsProvider =
    Provider.autoDispose<AsyncValue<List<AppNotification>>>((ref) {
  final user = ref.watch(currentUserProfileProvider).valueOrNull;
  if (user == null || !user.isActive) {
    return const AsyncData([]);
  }

  final rawAsync = ref.watch(rawNotificationsProvider);
  final customersAsync = user.isAdmin
      ? ref.watch(adminCustomersProvider)
      : ref.watch(salesCustomersProvider);
  final now = ref.watch(notificationNowProvider)();

  if (rawAsync.hasError && !rawAsync.hasValue) {
    return AsyncError(
      rawAsync.error!,
      rawAsync.stackTrace ?? StackTrace.current,
    );
  }
  if (rawAsync.isLoading && !rawAsync.hasValue) {
    return const AsyncLoading();
  }

  final persisted = rawAsync.valueOrNull ?? const <AppNotification>[];
  final customers = customersAsync.valueOrNull ?? const <Customer>[];
  final derived = NotificationRepository.deriveFollowUpNotifications(
    customers: customers,
    recipientId: user.uid,
    now: now,
  );

  return AsyncData(
    NotificationRepository.mergeNotifications(
      persisted: persisted,
      derived: derived,
    ),
  );
});

/// Unread notification badge count for the current active user.
final unreadNotificationsCountProvider = Provider.autoDispose<int>((ref) {
  final merged = ref.watch(mergedNotificationsProvider).valueOrNull;
  if (merged == null || merged.isEmpty) return 0;
  return merged.where((n) => !n.isRead && !n.isDismissed).length;
});
