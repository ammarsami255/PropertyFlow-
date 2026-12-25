import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_constants.dart';
import '../../data/notification_repository.dart';
import '../notifications_screen.dart';

/// Reusable AppBar bell icon with an unread badge (`99+` cap, hidden at 0).
class NotificationBellButton extends ConsumerWidget {
  const NotificationBellButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final badgeLabel = unreadCount > 99 ? '99+' : '$unreadCount';

    return IconButton(
      tooltip: AppConstants.msgNotificationsTitle,
      onPressed: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const NotificationsScreen()),
        );
      },
      icon: Badge(
        isLabelVisible: unreadCount > 0,
        backgroundColor: Colors.red.shade700,
        textColor: Colors.white,
        label: Text(
          badgeLabel,
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
        ),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}
