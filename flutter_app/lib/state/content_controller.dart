import 'dart:convert';
import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/services.dart' show rootBundle;
import '../core/utils.dart';
import '../models/models.dart';
import '../services/api.dart';
import '../services/local_store.dart';

class ActivityFilter {
  String query = '';
  String? categoryId;
  int? difficulty;
  int? maxMinutes;
  bool favoritesOnly = false;
  bool? completed; // null = all, true = done, false = not done
  bool get active =>
      categoryId != null || difficulty != null || maxMinutes != null || favoritesOnly || completed != null;
}

/// Categories, activities, game content, favorites and completion tracking.
/// Works offline: last successful download is cached, and a bundled copy of the
/// library (assets/data/content.json) is the final fallback.
class ContentController extends ChangeNotifier {
  ContentController(this.api, this.store);
  final Api api;
  final LocalStore store;

  bool loading = false;
  bool offline = false;
  List<Category> categories = [];
  List<Activity> activities = [];
  List<GameItem> games = [];
  Set<String> favActivities = {};
  Set<String> favGames = {};
  List<Completion> completions = [];
  Map<String, Category> catById = {};
  Map<String, Activity> actById = {};
  Map<String, GameItem> gameById = {};

  void _index() {
    // Deterministic order: category order, then activity slug. (Row order from
    // the database is not guaranteed and changes whenever a row is updated.)
    final rank = {for (var i = 0; i < categories.length; i++) categories[i].id: i};
    activities.sort((a, b) {
      final c = (rank[a.categoryId] ?? 999).compareTo(rank[b.categoryId] ?? 999);
      return c != 0 ? c : (a.slug ?? a.id).compareTo(b.slug ?? b.id);
    });
    catById = {for (final c in categories) c.id: c};
    actById = {for (final a in activities) a.id: a};
    gameById = {for (final g in games) g.id: g};
  }

  void _applyJson(Map<String, dynamic> j) {
    categories = (j['categories'] as List).map((e) => Category.fromJson(Map<String, dynamic>.from(e as Map))).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    activities = (j['activities'] as List).map((e) => Activity.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    games = (j['games'] as List).map((e) => GameItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    _index();
  }

  Future<void> load({bool force = false}) async {
    if (loading) return;
    loading = true;
    notifyListeners();

    if (categories.isEmpty) {
      try {
        _applyJson(store.contentCache ?? jsonDecode(await rootBundle.loadString('assets/data/content.json')) as Map<String, dynamic>);
      } catch (_) {}
      notifyListeners();
    }

    try {
      final cats = await api.fetchCategories();
      final acts = await api.fetchActivities();
      final gms = await api.fetchGames();
      if (acts.isNotEmpty) {
        categories = cats..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        activities = acts;
        games = gms;
        _index();
        await store.saveContentCache({
          'categories': categories.map((e) => e.toJson()).toList(),
          'activities': activities.map((e) => e.toJson()).toList(),
          'games': games.map((e) => e.toJson()).toList(),
        });
      }
      final f = await api.fetchFavorites();
      favActivities = f.activities;
      favGames = f.games;
      await flushPending();
      completions = await api.fetchCompletions();
      offline = false;
    } catch (e) {
      offline = isNetworkError(e);
    }
    loading = false;
    notifyListeners();
  }

  void reset() {
    favActivities = {};
    favGames = {};
    completions = [];
    notifyListeners();
  }

  // ------------------------------------------------------------ favorites
  bool isFavActivity(String id) => favActivities.contains(id);
  bool isFavGame(String id) => favGames.contains(id);

  Future<void> toggleFavActivity(String id) async {
    final on = !favActivities.contains(id);
    on ? favActivities.add(id) : favActivities.remove(id);
    notifyListeners();
    try {
      await api.setFavorite(activityId: id, on: on);
    } catch (e) {
      on ? favActivities.remove(id) : favActivities.add(id);
      notifyListeners();
      rethrow;
    }
  }

  Future<void> toggleFavGame(String id) async {
    final on = !favGames.contains(id);
    on ? favGames.add(id) : favGames.remove(id);
    notifyListeners();
    try {
      await api.setFavorite(gameId: id, on: on);
    } catch (e) {
      on ? favGames.remove(id) : favGames.add(id);
      notifyListeners();
      rethrow;
    }
  }

  // ----------------------------------------------------------- completion
  int completedCount(String activityId) => completions.where((c) => c.activityId == activityId).length;

  bool doneToday(String activityId) {
    final now = DateTime.now();
    return completions.any((c) =>
        c.activityId == activityId && c.at.year == now.year && c.at.month == now.month && c.at.day == now.day);
  }

  /// Returns true if saved online, false if queued for later (offline).
  Future<bool> complete(Activity a, String? coupleId, {String? note, int? rating}) async {
    final at = DateTime.now();
    completions = [Completion(a.id, at), ...completions];
    notifyListeners();
    try {
      await api.insertCompletion(a.id, coupleId, note: note, rating: rating);
      return true;
    } catch (e) {
      if (isNetworkError(e)) {
        final q = store.pendingCompletions
          ..add({'activity_id': a.id, 'couple_id': coupleId, 'note': note, 'rating': rating, 'at': at.toIso8601String()});
        await store.savePendingCompletions(q);
        return false;
      }
      completions = completions.where((c) => !(c.activityId == a.id && c.at == at)).toList();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> flushPending() async {
    final q = store.pendingCompletions;
    if (q.isEmpty) return;
    final left = <Map<String, dynamic>>[];
    for (final p in q) {
      try {
        await api.insertCompletion(p['activity_id'] as String, p['couple_id'] as String?,
            note: p['note'] as String?, rating: p['rating'] as int?, at: DateTime.tryParse(p['at'] as String? ?? ''));
      } catch (_) {
        left.add(p);
      }
    }
    await store.savePendingCompletions(left);
  }

  int get pendingCount => store.pendingCompletions.length;

  // ---------------------------------------------------------------- query
  List<Activity> search(ActivityFilter f, String lang) {
    final q = f.query.trim().toLowerCase();
    return activities.where((a) {
      if (f.categoryId != null && a.categoryId != f.categoryId) return false;
      if (f.difficulty != null && a.difficulty != f.difficulty) return false;
      if (f.maxMinutes != null && a.minutes > f.maxMinutes!) return false;
      if (f.favoritesOnly && !favActivities.contains(a.id)) return false;
      if (f.completed != null) {
        final done = completions.any((c) => c.activityId == a.id);
        if (done != f.completed) return false;
      }
      if (q.isNotEmpty) {
        final hay = '${a.titleEn} ${a.titleSw} ${a.descEn} ${a.descSw}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  List<Activity> inCategories(List<String> slugs) {
    final ids = categories.where((c) => slugs.contains(c.slug)).map((c) => c.id).toSet();
    return activities.where((a) => ids.contains(a.categoryId)).toList();
  }

  /// Same activity on both partners' phones for a given day.
  Activity? dailyChallenge(String seedKey) {
    final pool = inCategories(['couple_challenges', 'love_appreciation', 'communication', 'romance'])
        .where((a) => a.minutes <= 30 && (a.difficulty ?? 1) <= 2)
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    if (pool.isEmpty) return null;
    return pool[stableHash('$seedKey-${fmtDay(DateTime.now())}') % pool.length];
  }

  List<GameItem> gamesOfType(String type) => games.where((g) => g.type == type).toList();
}
