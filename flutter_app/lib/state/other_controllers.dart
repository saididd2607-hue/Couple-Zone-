import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../models/models.dart';
import '../services/api.dart';

class ProgressController extends ChangeNotifier {
  ProgressController(this.api);
  final Api api;
  Progress progress = const Progress();
  bool loading = false;
  Object? error;

  Future<void> load() async {
    loading = true;
    notifyListeners();
    try {
      progress = await api.fetchProgress();
      error = null;
    } catch (e) {
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  void reset() {
    progress = const Progress();
    notifyListeners();
  }
}

class NotificationsController extends ChangeNotifier {
  NotificationsController(this.api);
  final Api api;
  List<AppNotification> items = [];
  StreamSubscription<List<AppNotification>>? _sub;
  final Set<String> _seen = {};
  bool _first = true;
  void Function(AppNotification)? onNew;

  int get unread => items.where((n) => !n.isRead).length;

  void start() {
    _sub?.cancel();
    _first = true;
    _seen.clear();
    _sub = api.watchNotifications().listen((list) {
      items = list;
      for (final n in list) {
        if (_seen.add(n.id) && !_first && !n.isRead) onNew?.call(n);
      }
      _first = false;
      notifyListeners();
    }, onError: (_) {});
  }

  Future<void> markRead(AppNotification n) async {
    if (n.isRead) return;
    await api.markRead(n.id);
  }

  Future<void> markAllRead() => api.markAllRead();

  Future<void> remove(AppNotification n) async {
    items = items.where((e) => e.id != n.id).toList();
    notifyListeners();
    await api.deleteNotification(n.id);
  }

  void reset() {
    _sub?.cancel();
    _sub = null;
    items = [];
    _seen.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

class MemoriesController extends ChangeNotifier {
  MemoriesController(this.api);
  final Api api;
  List<Memory> items = [];
  bool loading = false;
  Object? error;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      items = await api.fetchMemories();
    } catch (e) {
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> add({
    required String coupleId,
    required String title,
    String? caption,
    required DateTime date,
    Uint8List? image,
  }) async {
    String? path;
    if (image != null) path = await api.uploadMemoryImage(coupleId, image);
    try {
      await api.insertMemory(coupleId: coupleId, title: title, caption: caption, date: date, mediaPath: path);
    } catch (e) {
      if (path != null) await api.removeFile('memories', path);
      rethrow;
    }
    await load();
  }

  Future<void> edit(Memory m, {required String title, String? caption, required DateTime date}) async {
    await api.updateMemory(m.id, {
      'title': title,
      'caption': caption,
      'memory_date': '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    });
    await load();
  }

  Future<void> toggleFavorite(Memory m) async {
    items = items.map((e) => e.id == m.id ? e.copyWith(isFavorite: !m.isFavorite) : e).toList();
    notifyListeners();
    try {
      await api.updateMemory(m.id, {'is_favorite': !m.isFavorite});
    } catch (e) {
      await load();
      rethrow;
    }
  }

  Future<void> remove(Memory m) async {
    await api.deleteMemory(m);
    items = items.where((e) => e.id != m.id).toList();
    notifyListeners();
  }

  void reset() {
    items = [];
    notifyListeners();
  }
}
