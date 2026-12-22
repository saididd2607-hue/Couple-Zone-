import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api.dart';
import '../services/local_store.dart';
import '../services/notification_service.dart';
import 'content_controller.dart';

class SettingsController extends ChangeNotifier {
  SettingsController(this.store, this.api, this.notifier) {
    settings = UserSettings(language: store.language, theme: store.theme);
  }
  final LocalStore store;
  final Api api;
  final NotificationService notifier;
  late UserSettings settings;

  Locale get locale => Locale(settings.language);
  ThemeMode get themeMode =>
      settings.theme == 'dark' ? ThemeMode.dark : (settings.theme == 'light' ? ThemeMode.light : ThemeMode.system);
  bool get onboardingSeen => store.onboardingSeen;

  Future<void> markOnboardingSeen() async {
    await store.setOnboardingSeen();
    notifyListeners();
  }

  /// After sign-in: server settings win, local choices are the fallback.
  Future<void> loadRemote() async {
    try {
      final s = await api.fetchSettings();
      if (s != null) {
        settings = s;
        await store.setLanguage(s.language);
        await store.setTheme(s.theme);
        notifyListeners();
      } else {
        await api.saveSettings(settings);
      }
    } catch (_) {}
  }

  Future<void> update(UserSettings s) async {
    settings = s;
    await store.setLanguage(s.language);
    await store.setTheme(s.theme);
    notifyListeners();
    try {
      if (api.uid != null) await api.saveSettings(s);
    } catch (_) {}
  }

  Future<void> setLanguage(String l) => update(settings.copyWith(language: l));
  Future<void> setTheme(String t) => update(settings.copyWith(theme: t));

  /// (Re)schedules the next 14 daily prompts in the current language.
  Future<void> rescheduleDaily(ContentController content, {required bool signedIn}) async {
    try {
      if (!signedIn || !settings.notifyDaily) {
        await notifier.cancelDaily();
        return;
      }
      final lang = settings.language;
      final pool = content.games.where((g) => g.type == 'romantic_question').toList();
      final prompts = <String>[
        ...pool.map((g) => g.text(lang)),
        ...content.activities.where((a) => a.minutes <= 15).take(20).map((a) => a.title(lang)),
      ];
      prompts.shuffle();
      await notifier.scheduleDaily(
        hhmm: settings.dailyTime,
        title: 'Couple Zone 💕',
        prompts: prompts.take(14).toList(),
      );
    } catch (_) {}
  }
}
