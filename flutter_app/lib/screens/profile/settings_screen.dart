import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../services/api.dart';
import '../../services/notification_service.dart';
import '../../state/auth_controller.dart';
import '../../state/content_controller.dart';
import '../../state/settings_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sc = context.watch<SettingsController>();
    final s = sc.settings;
    final content = context.read<ContentController>();

    Future<void> change(UserSettings next) async {
      await sc.update(next);
      if (context.mounted) await sc.rescheduleDaily(content, signedIn: true);
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.t('settings'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SectionTitle(context.t('language')),
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'en', label: Text('English')), ButtonSegment(value: 'sw', label: Text('Kiswahili'))],
          selected: {s.language},
          onSelectionChanged: (v) async {
            await sc.setLanguage(v.first);
            if (context.mounted) await sc.rescheduleDaily(content, signedIn: true);
          },
        ),
        SectionTitle(context.t('theme')),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'system', label: Text(context.t('theme_system')), icon: const Icon(Icons.brightness_auto)),
            ButtonSegment(value: 'light', label: Text(context.t('theme_light')), icon: const Icon(Icons.light_mode)),
            ButtonSegment(value: 'dark', label: Text(context.t('theme_dark')), icon: const Icon(Icons.dark_mode)),
          ],
          selected: {s.theme},
          onSelectionChanged: (v) => sc.setTheme(v.first),
        ),
        SectionTitle(context.t('notifications')),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            SwitchListTile(
              title: Text(context.t('notif_daily')),
              subtitle: Text(context.t('notif_daily_sub')),
              value: s.notifyDaily,
              onChanged: (v) async {
                if (v) await context.read<NotificationService>().requestPermission();
                await change(s.copyWith(notifyDaily: v));
              },
            ),
            ListTile(
              enabled: s.notifyDaily,
              title: Text(context.t('notif_time')),
              trailing: Text(s.dailyTime, style: const TextStyle(fontWeight: FontWeight.w800)),
              onTap: !s.notifyDaily
                  ? null
                  : () async {
                      final p = s.dailyTime.split(':');
                      final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 20, minute: int.tryParse(p[1]) ?? 0));
                      if (t != null) {
                        final hh = t.hour.toString().padLeft(2, '0');
                        final mm = t.minute.toString().padLeft(2, '0');
                        await change(s.copyWith(dailyTime: '$hh:$mm'));
                      }
                    },
            ),
            SwitchListTile(title: Text(context.t('notif_partner')), subtitle: Text(context.t('notif_partner_sub')), value: s.notifyPartner, onChanged: (v) => sc.update(s.copyWith(notifyPartner: v))),
            SwitchListTile(title: Text(context.t('notif_invites')), subtitle: Text(context.t('notif_invites_sub')), value: s.notifyInvites, onChanged: (v) => sc.update(s.copyWith(notifyInvites: v))),
          ]),
        ),
        SectionTitle(context.t('account')),
        AppCard(
          onTap: () async {
            final email = context.read<AuthController>().user?.email;
            if (email == null) return;
            try {
              await context.read<Api>().resetPassword(email);
              if (context.mounted) showSnack(context, context.t('reset_sent'));
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          },
          child: Row(children: [const Icon(Icons.lock_reset), const SizedBox(width: 12), Expanded(child: Text(context.t('change_password'))), const Icon(Icons.chevron_right)]),
        ),
        const SizedBox(height: 10),
        AppCard(
          onTap: () => _deleteAccount(context),
          child: Row(children: [
            Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
            const SizedBox(width: 12),
            Expanded(child: Text(context.t('delete_account'), style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w700))),
          ]),
        ),
        SectionTitle(context.t('about')),
        AppCard(child: Text(context.t('about_text'))),
        const SizedBox(height: 8),
        Center(child: Text('Couple Zone 1.0.0', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withAlpha(150)))),
      ]),
    );
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('delete_account')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(ctx.t('delete_account_msg')),
          const SizedBox(height: 12),
          TextField(controller: ctrl, decoration: InputDecoration(labelText: ctx.t('type_delete'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () {
              if (ctrl.text.trim().toUpperCase() == 'DELETE') Navigator.pop(ctx, true);
            },
            child: Text(ctx.t('delete')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (ok != true || !context.mounted) return;
    final api = context.read<Api>();
    try {
      await api.removeMyMemoryFiles();
      await api.deleteAccount();
      if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}
