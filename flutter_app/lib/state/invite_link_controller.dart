import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Receives invitation links (couplezone://invite?code=XXXXXXXX or the https
/// landing page with ?code=) and keeps the code until the user is signed in and
/// can see it. The code is also persisted, so e-mail verification or a restart
/// in between does not lose it.
class InviteLinkController extends ChangeNotifier {
  InviteLinkController(this._prefs);
  final SharedPreferences _prefs;
  static const _key = 'pending_invite_code';
  StreamSubscription<Uri>? _sub;
  String? pending;

  /// Extracts an 8-character code from a link, or null.
  static String? parse(Uri uri) {
    final scheme = uri.scheme;
    final isInvite = scheme == 'couplezone' || ((scheme == 'https' || scheme == 'http') && uri.path.contains('invite'));
    if (!isInvite) return null;
    final c = (uri.queryParameters['code'] ?? '').trim().toUpperCase();
    return RegExp(r'^[A-Z0-9]{8}$').hasMatch(c) ? c : null;
  }

  /// Accepts a raw code or a pasted link and returns a clean code, or null.
  static String? extractCode(String input) {
    final s = input.trim();
    final direct = s.toUpperCase();
    if (RegExp(r'^[A-Z0-9]{8}$').hasMatch(direct)) return direct;
    final uri = Uri.tryParse(s);
    return uri == null ? null : parse(uri);
  }

  Future<void> start() async {
    pending = _prefs.getString(_key);
    try {
      final links = AppLinks();
      final initial = await links.getInitialLink();
      if (initial != null) _handle(initial);
      _sub = links.uriLinkStream.listen(_handle, onError: (_) {});
    } catch (_) {
      // Deep links are a convenience; the manual code still works.
    }
    if (pending != null) notifyListeners();
  }

  void _handle(Uri uri) {
    final code = parse(uri);
    if (code == null) return;
    pending = code;
    _prefs.setString(_key, code);
    notifyListeners();
  }

  void clear() {
    pending = null;
    _prefs.remove(_key);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
