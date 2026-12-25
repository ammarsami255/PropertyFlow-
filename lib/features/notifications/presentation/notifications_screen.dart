import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../auth/data/auth_repository.dart';
import '../../customers/presentation/customer_details_screen.dart';
import '../data/notification_repository.dart';
import '../domain/app_notification_model.dart';

enum _NotificationFilter {
  all,
  unread,
  reassigned,
  followUps,
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  _NotificationFilter _filter = _NotificationFilter.all;
  bool _isMarkingAll = false;
  final Set<String> _busyIds = {};

  void _showSnackBar(
    String message, {
    Color backgroundColor = AppTheme.primaryColor,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
      ),
    );
  }

  List<AppNotification> _applyFilter(List<AppNotification> items) {
    switch (_filter) {
      case _NotificationFilter.all:
        return items;
      case _NotificationFilter.unread:
        return items.where((n) => !n.isRead).toList();
      case _NotificationFilter.reassigned:
        return items.where((n) => n.isReassigned).toList();
      case _NotificationFilter.followUps:
        return items.where((n) => n.isFollowUp).toList();
    }
  }

  String _emptyMessageForFilter(bool hasAny) {
    if (!hasAny) return AppConstants.msgNoNotifications;
    if (_filter == _NotificationFilter.unread) {
      return AppConstants.msgNoUnreadNotifications;
    }
    return AppConstants.msgNoFilteredNotifications;
  }

  Future<void> _markAsRead(AppNotification notification) async {
    if (notification.isRead ||
        notification.isDismissed ||
        _busyIds.contains(notification.id)) {
      return;
    }
    final user = ref.read(currentUserProfileProvider).valueOrNull;
    if (user == null || !user.isActive) return;

    setState(() => _busyIds.add(notification.id));
    try {
      await ref.read(notificationRepositoryProvider).markAsRead(
            notification: notification,
            companyId: user.companyId,
            recipientId: user.uid,
          );
    } catch (_) {
      _showSnackBar(
        AppConstants.msgNotificationActionFailed,
        backgroundColor: Colors.red,
      );
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(notification.id));
      }
    }
  }

  Future<void> _dismiss(AppNotification notification) async {
    if (notification.isDismissed || _busyIds.contains(notification.id)) return;
    final user = ref.read(currentUserProfileProvider).valueOrNull;
    if (user == null || !user.isActive) return;

    setState(() => _busyIds.add(notification.id));
    try {
      await ref.read(notificationRepositoryProvider).dismissNotification(
            notification: notification,
            companyId: user.companyId,
            recipientId: user.uid,
          );
    } catch (_) {
      _showSnackBar(
        AppConstants.msgNotificationActionFailed,
        backgroundColor: Colors.red,
      );
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(notification.id));
      }
    }
  }

  Future<void> _markAllAsRead(List<AppNotification> allItems) async {
    if (_isMarkingAll) return;
    final user = ref.read(currentUserProfileProvider).valueOrNull;
    if (user == null || !user.isActive) return;

    final unread =
        allItems.where((n) => !n.isRead && !n.isDismissed).toList();
    if (unread.isEmpty) return;

    setState(() => _isMarkingAll = true);
    try {
      await ref.read(notificationRepositoryProvider).markAllAsRead(
            unread: unread,
            companyId: user.companyId,
            recipientId: user.uid,
          );
      _showSnackBar(AppConstants.msgAllMarkedRead);
    } catch (_) {
      _showSnackBar(
        AppConstants.msgNotificationActionFailed,
        backgroundColor: Colors.red,
      );
    } finally {
      if (mounted) {
        setState(() => _isMarkingAll = false);
      }
    }
  }

  void _openNotification(AppNotification notification) {
    if (!notification.isRead) {
      unawaited(_markAsRead(notification));
    }
    final customerId = notification.customerId.trim();
    if (customerId.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CustomerDetailsScreen(customerId: customerId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProfileProvider).valueOrNull;
    final notificationsAsync = ref.watch(mergedNotificationsProvider);
    final dateFormatter = DateFormat('yyyy/MM/dd - hh:mm a');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: AppBar(
          title: const Text(
            AppConstants.msgNotificationsTitle,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: (user == null || !user.isActive)
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    AppConstants.msgAccountDisabled,
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : notificationsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 48,
                          color: Colors.red.shade400,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          AppConstants.msgGenericError,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () =>
                              ref.invalidate(rawNotificationsProvider),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (allItems) {
                  final unreadCount =
                      allItems.where((n) => !n.isRead && !n.isDismissed).length;
                  final filtered = _applyFilter(allItems);

                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: Padding(
                        padding: context.screenPadding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Filters & Mark All Read bar
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        _buildFilterChip(
                                          label: 'الكل',
                                          value: _NotificationFilter.all,
                                        ),
                                        _buildFilterChip(
                                          label: unreadCount > 0
                                              ? 'غير مقروء ($unreadCount)'
                                              : 'غير مقروء',
                                          value: _NotificationFilter.unread,
                                        ),
                                        _buildFilterChip(
                                          label: 'نقل العملاء',
                                          value: _NotificationFilter.reassigned,
                                        ),
                                        _buildFilterChip(
                                          label: 'المتابعات',
                                          value: _NotificationFilter.followUps,
                                        ),
                                      ],
                                    ),
                                    TextButton.icon(
                                      onPressed:
                                          (unreadCount == 0 || _isMarkingAll)
                                              ? null
                                              : () => _markAllAsRead(allItems),
                                      icon: _isMarkingAll
                                          ? const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.done_all,
                                              size: 18,
                                            ),
                                      label: const Text(
                                        AppConstants.msgMarkAllRead,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // List or Empty State
                            Expanded(
                              child: filtered.isEmpty
                                  ? Card(
                                      child: Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(32),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.notifications_none,
                                                size: 48,
                                                color: Colors.grey.shade400,
                                              ),
                                              const SizedBox(height: 12),
                                              Text(
                                                _emptyMessageForFilter(
                                                  allItems.isNotEmpty,
                                                ),
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: Colors.grey.shade600,
                                                  fontSize: 15,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: filtered.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, index) {
                                        final item = filtered[index];
                                        return _buildNotificationCard(
                                          item,
                                          dateFormatter: dateFormatter,
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required _NotificationFilter value,
  }) {
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppTheme.primaryColor.withValues(alpha: 0.14),
      labelStyle: TextStyle(
        color: selected ? AppTheme.primaryColor : AppTheme.textPrimary,
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        fontSize: 13,
      ),
      side: BorderSide(
        color: selected ? AppTheme.primaryColor : AppTheme.borderColor,
      ),
      onSelected: (_) => setState(() => _filter = value),
    );
  }

  Widget _buildNotificationCard(
    AppNotification notification, {
    required DateFormat dateFormatter,
  }) {
    final color = AppConstants.notificationTypeColor(notification.type);
    final icon = AppConstants.notificationTypeIcon(notification.type);
    final typeLabel = AppConstants.notificationTypeLabel(notification.type);
    final isUnread = !notification.isRead;
    final isBusy = _busyIds.contains(notification.id);

    return Card(
      color: isUnread
          ? AppTheme.primaryColor.withValues(alpha: 0.04)
          : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isUnread
              ? AppTheme.primaryColor.withValues(alpha: 0.35)
              : AppTheme.borderColor,
          width: isUnread ? 1.2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openNotification(notification),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: color.withValues(alpha: 0.12),
                    child: Icon(icon, size: 20, color: color),
                  ),
                  if (isUnread)
                    Positioned(
                      top: -1,
                      right: -1,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            typeLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: color,
                            ),
                          ),
                        ),
                        Text(
                          dateFormatter.format(notification.createdAt.toLocal()),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      notification.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: isUnread ? FontWeight.bold : FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      notification.body,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isUnread)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      tooltip: AppConstants.msgMarkAsRead,
                      icon: Icon(
                        Icons.mark_email_read_outlined,
                        size: 19,
                        color: AppTheme.primaryColor,
                      ),
                      onPressed: isBusy ? null : () => _markAsRead(notification),
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    tooltip: AppConstants.msgDismissNotification,
                    icon: Icon(
                      Icons.close,
                      size: 19,
                      color: Colors.grey.shade600,
                    ),
                    onPressed: isBusy ? null : () => _dismiss(notification),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
