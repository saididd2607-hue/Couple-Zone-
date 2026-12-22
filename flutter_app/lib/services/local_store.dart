import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Thin wrapper over SharedPreferences for caches, flags and the offline queue.
class LocalStore {
  final SharedPreferences prefs;
  LocalStore(this.prefs);

  bool get onboardingSeen => prefs.getBool('onboarding_seen') ?? false;
  Future<void> setOnboardingSeen() => prefs.setBool('onboarding_seen', true);

  String get language => prefs.getString('language') ?? 'en';
  Future<void> setLanguage(String v) => prefs.setString('language', v);

  String get theme => prefs.getString('theme') ?? 'system';
  Future<void> setTheme(String v) => prefs.setString('theme', v);

  /// Cached content (categories, activities, games) as raw JSON.
  Map<String, dynamic>? get contentCache {
    final s = prefs.getString('content_cache');
    if (s == null) return null;
    try {
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveContentCache(Map<String, dynamic> j) => prefs.setString('content_cache', jsonEncode(j));

  List<String> surprisedIds(String bucket) => prefs.getStringList('surprise_$bucket') ?? <String>[];
  Future<void> saveSurprised(String bucket, List<String> ids) => prefs.setStringList('surprise_$bucket', ids);

  /// Completions made while offline, flushed on next load.
  List<Map<String, dynamic>> get pendingCompletions {
    final s = prefs.getString('pending_completions');
    if (s == null) return [];
    try {
      return (jsonDecode(s) as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> savePendingCompletions(List<Map<String, dynamic>> l) =>
      prefs.setString('pending_completions', jsonEncode(l));

  Future<void> clearUserData() async {
    await prefs.remove('pending_completions');
  }
}
