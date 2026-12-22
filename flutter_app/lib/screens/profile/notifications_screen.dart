import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../state/other_controllers.dart';
import 'settings_screen.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static IconData _icon(String type) {
    switch (type) {
      case 'partner_activity':
        return Icons.check_circle;
      case 'partner_memory':
        return Icons.photo_album;
      case 'partner_joined':
        return Icons.favorite;
      case 'invite_rejected':
        return Icons.heart_broken;
      case 'partner_disconnected':
        return Icons.link_off;
      case 'game_invite':
        return Icons.sports_esports;
      default:
        return Icons.notifications;
    }
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.watch<NotificationsController>();
    final lang = context.lang;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('notifications')),
        actions: [
          IconButton(
            tooltip: context.t('mark_all_read'),
            icon: const Icon(Icons.done_all),
            onPressed: nc.unread == 0
                ? null
                : () async {
                    try {
                      await nc.markAllRead();
                    } catch (e) {
                      if (context.mounted) showError(context, e);
                    }
                  },
          ),
          IconButton(tooltip: context.t('settings'), icon: const Icon(Icons.tune), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
        ],
      ),
      body: nc.items.isEmpty
          ? EmptyState(icon: Icons.notifications_none, title: context.t('no_notifications'), message: context.t('no_notifications_sub'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: nc.items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final n = nc.items[i];
                final text = Strings.notification(lang, n);
                return Dismissible(
                  key: ValueKey(n.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.error, borderRadius: BorderRadius.circular(22)),
                    child: const Icon(Icons.delete, color: Colors.white),
                  ),
                  onDismissed: (_) => nc.remove(n),
                  child: AppCard(
                    color: n.isRead ? null : AppColors.wine.fade(0.08),
                    onTap: () => nc.markRead(n),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CircleAvatar(backgroundColor: AppColors.wine.fade(0.15), child: Icon(_icon(n.type), color: AppColors.wine)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(text.$1, style: TextStyle(fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(text.$2),
                          const SizedBox(height: 4),
                          Text(fmtDate(n.createdAt.toLocal(), lang), style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurface.fade(0.55))),
                        ]),
                      ),
                      if (!n.isRead) const Icon(Icons.circle, size: 10, color: AppColors.wine),
                    ]),
                  ),
                );
              },
            ),
    );
  }
}
