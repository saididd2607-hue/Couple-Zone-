import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Local notifications: daily relationship prompts (scheduled 14 days ahead,
/// refreshed on every app start) and foreground alerts for partner activity.
/// Delivering notifications while the app is fully closed for *partner* events
/// would need Firebase Cloud Messaging - see README "Push notifications".
class NotificationService {
  final FlutterLocalNotificationsPlugin _p = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _daily = AndroidNotificationDetails(
    'daily_prompts',
    'Daily prompts',
    channelDescription: 'A gentle daily relationship prompt',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
  );
  static const _partner = AndroidNotificationDetails(
    'partner_activity',
    'Partner activity',
    channelDescription: 'Updates from your partner',
    importance: Importance.high,
    priority: Priority.high,
  );

  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    const init = InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'));
    await _p.initialize(init);
    _ready = true;
  }

  Future<bool> requestPermission() async {
    await init();
    final android = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final ok = await android?.requestNotificationsPermission();
    return ok ?? true;
  }

  Future<void> showNow(int id, String title, String body) async {
    await init();
    await _p.show(id, title, body, const NotificationDetails(android: _partner));
  }

  Future<void> cancelDaily() async {
    await init();
    for (var i = 0; i < 14; i++) {
      await _p.cancel(1000 + i);
    }
  }

  /// [prompts] are already localized; one is used per day.
  Future<void> scheduleDaily({
    required String hhmm,
    required String title,
    required List<String> prompts,
  }) async {
    await init();
    await cancelDaily();
    if (prompts.isEmpty) return;
    final parts = hhmm.split(':');
    final h = int.tryParse(parts[0]) ?? 20;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    final now = DateTime.now();
    for (var i = 0; i < 14; i++) {
      var local = DateTime(now.year, now.month, now.day + i, h, m);
      if (!local.isAfter(now)) continue;
      // Schedule by absolute instant (UTC) so no device time-zone lookup is needed.
      final when = tz.TZDateTime.from(local.toUtc(), tz.UTC);
      await _p.zonedSchedule(
        1000 + i,
        title,
        prompts[i % prompts.length],
        when,
        const NotificationDetails(android: _daily),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }
}
