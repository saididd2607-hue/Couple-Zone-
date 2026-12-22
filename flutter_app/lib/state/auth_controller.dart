import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';
import '../services/api.dart';

class AuthController extends ChangeNotifier {
  AuthController(this.api);
  final Api api;

  User? user;
  Profile? profile;
  bool isAdmin = false;
  bool initializing = true;
  bool recovering = false;
  String? pendingEmail;
  StreamSubscription<AuthState>? _sub;

  String? get userId => user?.id;
  bool get signedIn => user != null;
  bool get verified => user?.emailConfirmedAt != null;
  String get displayName =>
      (profile?.displayName.isNotEmpty ?? false) ? profile!.displayName : (user?.email?.split('@').first ?? '');

  Future<void> init() async {
    user = api.c.auth.currentUser;
    _sub = api.c.auth.onAuthStateChange.listen(_onAuth);
    if (user != null) await _loadProfile();
    initializing = false;
    notifyListeners();
  }

  Future<void> _onAuth(AuthState s) async {
    final prev = user?.id;
    user = s.session?.user;
    if (s.event == AuthChangeEvent.passwordRecovery) recovering = true;
    if (user == null) {
      profile = null;
      isAdmin = false;
      recovering = false;
    } else if (prev != user!.id || s.event == AuthChangeEvent.userUpdated) {
      await _loadProfile();
    }
    notifyListeners();
  }

  Future<void> _loadProfile() async {
    try {
      profile = await api.fetchProfile(user!.id);
      isAdmin = await api.isAdmin();
    } catch (_) {
      // Offline: keep what we have.
    }
  }

  Future<void> refreshProfile() async {
    if (user == null) return;
    await _loadProfile();
    notifyListeners();
  }

  /// Returns true when a session was created (e-mail confirmation disabled).
  Future<bool> signUp(String email, String password, String name) async {
    final r = await api.signUp(email, password, name);
    pendingEmail = email.trim();
    return r.session != null;
  }

  Future<void> signIn(String email, String password) async {
    await api.signIn(email, password);
  }

  Future<void> signOut() async {
    await api.signOut();
  }

  Future<void> finishRecovery() async {
    recovering = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
