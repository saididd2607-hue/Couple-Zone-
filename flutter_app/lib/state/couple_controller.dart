import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';
import '../services/api.dart';

enum ConnectionStatus { none, waiting, connected }

class CoupleController extends ChangeNotifier {
  CoupleController(this.api);
  final Api api;

  bool loading = false;
  Object? error;
  Couple? couple;
  List<Member> members = [];
  Invite? invite;
  RealtimeChannel? _channel;
  String? _me;

  Member? get partner {
    for (final m in members) {
      if (m.profile.id != _me) return m;
    }
    return null;
  }

  bool get hasSpace => couple != null;
  bool get connected => couple != null && members.length >= 2;
  ConnectionStatus get status =>
      couple == null ? ConnectionStatus.none : (connected ? ConnectionStatus.connected : ConnectionStatus.waiting);
  String? get coupleId => couple?.id;

  Future<void> start(String userId) async {
    _me = userId;
    await load();
    _channel?.unsubscribe();
    _channel = api.watchTable('couple-members-$userId', 'couple_members', () => load(silent: true));
  }

  Future<void> load({bool silent = false}) async {
    if (_me == null) return;
    if (!silent) {
      loading = true;
      error = null;
      notifyListeners();
    }
    try {
      couple = await api.fetchMyCouple();
      if (couple == null) {
        members = [];
        invite = null;
      } else {
        members = await api.fetchMembers(couple!.id);
        invite = members.length < 2 ? await api.fetchPendingInvite(couple!.id) : null;
      }
      error = null;
    } catch (e) {
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> createSpace(String name) async {
    couple = await api.createCouple(name);
    await load(silent: true);
  }

  Future<Invite> newInvite() async {
    final i = await api.createInvite();
    invite = i;
    notifyListeners();
    return i;
  }

  Future<void> revokeInvite() async {
    await api.revokeInvite();
    invite = null;
    notifyListeners();
  }

  Future<Map<String, dynamic>> preview(String code) => api.previewInvite(code.trim().toUpperCase());

  Future<bool> respond(String code, bool accept) async {
    final r = await api.respondInvite(code.trim().toUpperCase(), accept);
    await load(silent: true);
    return r['status'] == 'accepted';
  }

  Future<void> leave() async {
    await api.leaveCouple();
    await load(silent: true);
  }

  Future<void> update({String? name, DateTime? anniversary}) async {
    if (couple == null) return;
    await api.updateCouple(couple!.id, name: name, anniversary: anniversary);
    await load(silent: true);
  }

  void reset() {
    _channel?.unsubscribe();
    _channel = null;
    _me = null;
    couple = null;
    members = [];
    invite = null;
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}
