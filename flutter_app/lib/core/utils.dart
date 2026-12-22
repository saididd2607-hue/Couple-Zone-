import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

extension ColorFade on Color {
  /// Opacity helper that works on every Flutter version.
  Color fade(double o) => withAlpha((o.clamp(0.0, 1.0) * 255).round());
}

Color hexColor(String hex, {Color fallback = const Color(0xFF8E3B5A)}) {
  var h = hex.replaceAll('#', '');
  if (h.length == 6) h = 'FF$h';
  final v = int.tryParse(h, radix: 16);
  return v == null ? fallback : Color(v);
}

String fmtDate(DateTime d, String lang) => DateFormat.yMMMd(lang).format(d);
String fmtMonth(DateTime d, String lang) => DateFormat.yMMMM(lang).format(d);
String fmtDay(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

String? validateEmail(String? v) {
  final s = (v ?? '').trim();
  if (s.isEmpty) return 'v_required';
  final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(s);
  return ok ? null : 'v_email';
}

String? validatePassword(String? v) {
  final s = v ?? '';
  if (s.isEmpty) return 'v_required';
  if (s.length < 8) return 'v_password_short';
  if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) return 'v_password_weak';
  return null;
}

String? validateRequired(String? v) => (v ?? '').trim().isEmpty ? 'v_required' : null;

String randomToken([int len = 12]) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random.secure();
  return List.generate(len, (_) => chars[r.nextInt(chars.length)]).join();
}

/// Deterministic pseudo-random int from a string (same on both phones).
int stableHash(String s) {
  var h = 2166136261;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 16777619) & 0x7fffffff;
  }
  return h;
}

bool isNetworkError(Object e) {
  final s = e.toString().toLowerCase();
  return s.contains('socketexception') ||
      s.contains('clientexception') ||
      s.contains('failed host lookup') ||
      s.contains('connection') ||
      s.contains('timeout') ||
      s.contains('network');
}

const Map<String, IconData> kIcons = {
  'favorite': Icons.favorite,
  'forum': Icons.forum,
  'psychology': Icons.psychology,
  'sports_esports': Icons.sports_esports,
  'emoji_events': Icons.emoji_events,
  'volunteer_activism': Icons.volunteer_activism,
  'photo_album': Icons.photo_album,
  'explore': Icons.explore,
  'restaurant': Icons.restaurant,
  'spa': Icons.spa,
  'school': Icons.school,
  'star': Icons.star,
  'celebration': Icons.celebration,
  'local_cafe': Icons.local_cafe,
  'music_note': Icons.music_note,
  'flight': Icons.flight,
};

IconData iconFor(String name) => kIcons[name] ?? Icons.favorite;
