import 'dart:async';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/env.dart';
import '../core/utils.dart';
import '../models/models.dart';

/// All remote calls live here. Security is enforced by Row Level Security in the
/// database; this class never uses a service-role key.
class Api {
  SupabaseClient get c => Supabase.instance.client;
  String? get uid => c.auth.currentUser?.id;

  final Map<String, _Signed> _signed = {};

  // ---------------------------------------------------------------- auth
  Future<AuthResponse> signUp(String email, String password, String name) => c.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'display_name': name.trim()},
        emailRedirectTo: Env.authRedirect,
      );

  Future<AuthResponse> signIn(String email, String password) =>
      c.auth.signInWithPassword(email: email.trim(), password: password);

  Future<void> signOut() => c.auth.signOut();

  Future<void> resetPassword(String email) =>
      c.auth.resetPasswordForEmail(email.trim(), redirectTo: Env.authRedirect);

  Future<void> resendVerification(String email) =>
      c.auth.resend(type: OtpType.signup, email: email.trim(), emailRedirectTo: Env.authRedirect);

  /// Confirms a sign-up with the numeric code from the e-mail.
  Future<AuthResponse> verifySignupCode(String email, String code) =>
      c.auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.signup);

  Future<void> updatePassword(String password) => c.auth.updateUser(UserAttributes(password: password));

  Future<void> signInWithGoogle() => c.auth.signInWithOAuth(OAuthProvider.google, redirectTo: Env.authRedirect);

  Future<void> deleteAccount() async {
    await c.rpc('delete_my_account');
    try {
      await c.auth.signOut();
    } catch (_) {}
  }

  // ------------------------------------------------------------- profile
  Future<Profile?> fetchProfile(String id) async {
    final r = await c.from('profiles').select().eq('id', id).maybeSingle();
    return r == null ? null : Profile.fromJson(r);
  }

  Future<void> updateProfile(Map<String, dynamic> values) async {
    await c.from('profiles').update(values).eq('id', uid!);
  }

  Future<bool> isAdmin() async {
    final r = await c.from('app_admins').select('user_id').eq('user_id', uid!).maybeSingle();
    return r != null;
  }

  Future<String> uploadAvatar(Uint8List bytes) async {
    final path = '${uid!}/${randomToken()}.jpg';
    await c.storage.from('avatars').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return path;
  }

  Future<void> removeFile(String bucket, String path) async {
    try {
      await c.storage.from(bucket).remove([path]);
    } catch (_) {}
  }

  // ------------------------------------------------------------ settings
  Future<UserSettings?> fetchSettings() async {
    final r = await c.from('user_settings').select().eq('user_id', uid!).maybeSingle();
    return r == null ? null : UserSettings.fromJson(r);
  }

  Future<void> saveSettings(UserSettings s) async {
    await c.from('user_settings').upsert(s.toJson(uid!), onConflict: 'user_id');
  }

  // -------------------------------------------------------------- couple
  Future<Couple?> fetchMyCouple() async {
    final cid = await c
        .from('couple_members')
        .select('couple_id')
        .eq('user_id', uid!)
        .eq('status', 'active')
        .maybeSingle();
    if (cid == null) return null;
    final r = await c.from('couples').select().eq('id', cid['couple_id'] as String).eq('status', 'active').maybeSingle();
    return r == null ? null : Couple.fromJson(r);
  }

  Future<List<Member>> fetchMembers(String coupleId) async {
    final rows = await c.from('couple_members').select('user_id, role').eq('couple_id', coupleId).eq('status', 'active');
    final out = <Member>[];
    for (final r in rows) {
      final p = await fetchProfile(r['user_id'] as String);
      if (p != null) out.add(Member(p, r['role'] as String));
    }
    return out;
  }

  Future<Invite?> fetchPendingInvite(String coupleId) async {
    final r = await c
        .from('couple_invites')
        .select()
        .eq('couple_id', coupleId)
        .eq('status', 'pending')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .maybeSingle();
    return r == null ? null : Invite.fromJson(r);
  }

  Future<Couple> createCouple(String name) async {
    final r = await c.rpc('create_couple', params: {'p_name': name});
    return Couple.fromJson(Map<String, dynamic>.from(r as Map));
  }

  Future<Invite> createInvite() async {
    final r = await c.rpc('create_invite');
    return Invite.fromJson(Map<String, dynamic>.from(r as Map));
  }

  Future<void> revokeInvite() async => c.rpc('revoke_invite');

  Future<Map<String, dynamic>> previewInvite(String code) async {
    final r = await c.rpc('preview_invite', params: {'p_code': code});
    return Map<String, dynamic>.from(r as Map);
  }

  Future<Map<String, dynamic>> respondInvite(String code, bool accept) async {
    final r = await c.rpc('respond_invite', params: {'p_code': code, 'p_accept': accept});
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> leaveCouple() async => c.rpc('leave_couple');

  Future<void> updateCouple(String id, {String? name, DateTime? anniversary}) async {
    final v = <String, dynamic>{};
    if (name != null) v['name'] = name;
    if (anniversary != null) v['anniversary'] = fmtDay(anniversary);
    if (v.isNotEmpty) await c.from('couples').update(v).eq('id', id);
  }

  RealtimeChannel watchTable(String name, String table, void Function() onChange) {
    return c
        .channel(name)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  // ------------------------------------------------------------- content
  Future<List<Category>> fetchCategories() async {
    final rows = await c.from('categories').select().order('sort_order');
    return rows.map<Category>((r) => Category.fromJson(r)).toList();
  }

  Future<List<Activity>> fetchActivities({bool includeInactive = false}) async {
    var q = c.from('activities').select();
    if (!includeInactive) q = q.eq('is_active', true);
    final rows = await q.order('created_at').limit(5000);
    return rows.map<Activity>((r) => Activity.fromJson(r)).toList();
  }

  Future<List<GameItem>> fetchGames() async {
    final rows = await c.from('games').select().eq('is_active', true).limit(5000);
    return rows.map<GameItem>((r) => GameItem.fromJson(r)).toList();
  }

  // ----------------------------------------------- favorites / completion
  Future<({Set<String> activities, Set<String> games})> fetchFavorites() async {
    final rows = await c.from('favorites').select('activity_id, game_id').eq('user_id', uid!);
    final a = <String>{};
    final g = <String>{};
    for (final r in rows) {
      if (r['activity_id'] != null) a.add(r['activity_id'] as String);
      if (r['game_id'] != null) g.add(r['game_id'] as String);
    }
    return (activities: a, games: g);
  }

  Future<void> setFavorite({String? activityId, String? gameId, required bool on}) async {
    final col = activityId != null ? 'activity_id' : 'game_id';
    final id = activityId ?? gameId!;
    if (on) {
      await c.from('favorites').insert({'user_id': uid!, col: id});
    } else {
      await c.from('favorites').delete().eq('user_id', uid!).eq(col, id);
    }
  }

  Future<List<Completion>> fetchCompletions() async {
    final rows = await c
        .from('completed_activities')
        .select('activity_id, completed_at')
        .eq('user_id', uid!)
        .order('completed_at', ascending: false)
        .limit(1000);
    return rows
        .map<Completion>((r) => Completion(r['activity_id'] as String, DateTime.parse(r['completed_at'] as String).toLocal()))
        .toList();
  }

  Future<void> insertCompletion(String activityId, String? coupleId, {String? note, int? rating, DateTime? at}) async {
    await c.from('completed_activities').insert({
      'user_id': uid!,
      'activity_id': activityId,
      if (coupleId != null) 'couple_id': coupleId,
      if (note != null && note.isNotEmpty) 'note': note,
      if (rating != null) 'rating': rating,
      if (at != null) 'completed_at': at.toUtc().toIso8601String(),
    });
  }

  Future<Progress> fetchProgress() async {
    final off = DateTime.now().timeZoneOffset.inMinutes;
    final r = await c.rpc('my_progress', params: {'p_tz_offset_minutes': off});
    return Progress.fromJson(Map<String, dynamic>.from(r as Map));
  }

  // ------------------------------------------------------------ memories
  Future<List<Memory>> fetchMemories() async {
    final rows = await c.from('memories').select().order('memory_date', ascending: false).order('created_at', ascending: false);
    return rows.map<Memory>((r) => Memory.fromJson(r)).toList();
  }

  Future<String> uploadMemoryImage(String coupleId, Uint8List bytes) async {
    final path = '$coupleId/${randomToken()}.jpg';
    await c.storage.from('memories').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return path;
  }

  Future<void> insertMemory({
    required String coupleId,
    required String title,
    String? caption,
    required DateTime date,
    String? mediaPath,
  }) async {
    await c.from('memories').insert({
      'couple_id': coupleId,
      'created_by': uid!,
      'title': title,
      'caption': caption,
      'memory_date': fmtDay(date),
      'media_path': mediaPath,
    });
  }

  Future<void> updateMemory(String id, Map<String, dynamic> values) async {
    await c.from('memories').update(values).eq('id', id);
  }

  Future<void> deleteMemory(Memory m) async {
    await c.from('memories').delete().eq('id', m.id);
    if (m.mediaPath != null) await removeFile('memories', m.mediaPath!);
  }

  /// Deletes media of memories I created (used before account deletion).
  Future<void> removeMyMemoryFiles() async {
    final rows = await c.from('memories').select('media_path').eq('created_by', uid!);
    final paths = rows.map((r) => r['media_path']).whereType<String>().toList();
    if (paths.isNotEmpty) {
      try {
        await c.storage.from('memories').remove(paths);
      } catch (_) {}
    }
  }

  /// Signed URL for a private object, cached until shortly before expiry.
  Future<String> signedUrl(String bucket, String path) async {
    final key = '$bucket/$path';
    final hit = _signed[key];
    if (hit != null && hit.expires.isAfter(DateTime.now().add(const Duration(minutes: 5)))) return hit.url;
    final url = await c.storage.from(bucket).createSignedUrl(path, 3600);
    _signed[key] = _Signed(url, DateTime.now().add(const Duration(hours: 1)));
    return url;
  }

  String publicUrl(String path) => c.storage.from('illustrations').getPublicUrl(path);

  // --------------------------------------------------------------- games
  Future<GameSession> createSession(String coupleId, String type, List<List<String>> rounds, {Map<String, dynamic>? meta, String status = 'active'}) async {
    final r = await c
        .from('game_sessions')
        .insert({
          'couple_id': coupleId,
          'game_type': type,
          'created_by': uid!,
          'rounds': rounds.map((ids) => {'ids': ids}).toList(),
          'meta': meta ?? {},
          'status': status,
        })
        .select()
        .single();
    return GameSession.fromJson(r);
  }

  Future<GameSession?> fetchSession(String id) async {
    final r = await c.from('game_sessions').select().eq('id', id).maybeSingle();
    return r == null ? null : GameSession.fromJson(r);
  }

  Future<List<GameSession>> fetchSessions({String? type, bool activeOnly = false, int limit = 20}) async {
    var q = c.from('game_sessions').select();
    if (type != null) q = q.eq('game_type', type);
    if (activeOnly) q = q.eq('status', 'active');
    final rows = await q.order('created_at', ascending: false).limit(limit);
    return rows.map<GameSession>((r) => GameSession.fromJson(r)).toList();
  }

  Stream<GameSession?> watchSession(String id) => c
      .from('game_sessions')
      .stream(primaryKey: ['id'])
      .eq('id', id)
      .map((rows) => rows.isEmpty ? null : GameSession.fromJson(rows.first));

  Stream<List<GameAnswer>> watchAnswers(String sessionId) => c
      .from('game_answers')
      .stream(primaryKey: ['id'])
      .eq('session_id', sessionId)
      .map((rows) => rows.map(GameAnswer.fromJson).toList());

  Future<List<GameAnswer>> fetchAnswers(String sessionId) async {
    final rows = await c.from('game_answers').select().eq('session_id', sessionId);
    return rows.map<GameAnswer>((r) => GameAnswer.fromJson(r)).toList();
  }

  Future<void> submitAnswers(String sessionId, int round, Map<String, String> kindToValue) async {
    final rows = kindToValue.entries
        .map((e) => {'session_id': sessionId, 'round_index': round, 'user_id': uid!, 'kind': e.key, 'value': e.value})
        .toList();
    await c.from('game_answers').upsert(rows, onConflict: 'session_id,round_index,user_id,kind', ignoreDuplicates: true);
  }

  /// Advances only if the round has not already been advanced by the partner.
  Future<void> advanceRound(String sessionId, int from, {required bool last}) async {
    await c
        .from('game_sessions')
        .update({'current_round': from + 1, if (last) 'status': 'finished'})
        .eq('id', sessionId)
        .eq('current_round', from);
  }

  Future<void> abandonSession(String id) async {
    await c.from('game_sessions').update({'status': 'abandoned'}).eq('id', id);
  }

  // ------------------------------------------------------- notifications
  Stream<List<AppNotification>> watchNotifications() => c
      .from('notifications')
      .stream(primaryKey: ['id'])
      .eq('user_id', uid!)
      .order('created_at', ascending: false)
      .map((rows) => rows.map(AppNotification.fromJson).toList());

  Future<void> markRead(String id) async => c.from('notifications').update({'is_read': true}).eq('id', id);
  Future<void> markAllRead() async => c.from('notifications').update({'is_read': true}).eq('user_id', uid!).eq('is_read', false);
  Future<void> deleteNotification(String id) async => c.from('notifications').delete().eq('id', id);

  // ------------------------------------------------------------- reports
  Future<void> report({String? activityId, String? gameId, required String reason, String? details}) async {
    await c.from('reports').insert({
      'reporter_id': uid!,
      if (activityId != null) 'activity_id': activityId,
      if (gameId != null) 'game_id': gameId,
      'reason': reason,
      if (details != null && details.isNotEmpty) 'details': details,
    });
  }

  // --------------------------------------------------------------- admin
  Future<Map<String, dynamic>> adminStats() async {
    final r = await c.rpc('admin_stats');
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> adminSaveActivity(Map<String, dynamic> values, {String? id}) async {
    if (id == null) {
      await c.from('activities').insert({...values, 'created_by': uid!});
    } else {
      await c.from('activities').update(values).eq('id', id);
    }
  }

  Future<void> adminSaveCategory(Map<String, dynamic> values, {String? id}) async {
    if (id == null) {
      await c.from('categories').insert(values);
    } else {
      await c.from('categories').update(values).eq('id', id);
    }
  }

  /// Uploads an image and returns the value to store in `image_path`.
  /// Activity photos go to the `activity-images` bucket and are returned with
  /// the `activity-images/` prefix so the UI knows which bucket to read.
  Future<String> adminUploadIllustration(Uint8List bytes, String ext, {bool activity = false}) async {
    final path = '${randomToken(16)}.$ext';
    final type = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
    final bucket = activity ? 'activity-images' : 'illustrations';
    await c.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
    return activity ? 'activity-images/$path' : path;
  }

  Future<List<ReportRow>> adminReports({bool openOnly = true}) async {
    var q = c.from('reports').select('*, activities(title_en), games(text_en)');
    if (openOnly) q = q.eq('status', 'open');
    final rows = await q.order('created_at', ascending: false).limit(200);
    return rows.map<ReportRow>((r) => ReportRow.fromJson(r)).toList();
  }

  Future<void> adminResolveReport(String id, String status) async {
    await c.from('reports').update({
      'status': status,
      'resolved_by': uid!,
      'resolved_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
  }

  Future<void> adminDeleteReport(String id) async => c.from('reports').delete().eq('id', id);

  Future<void> adminSetActivityActive(String id, bool active) async {
    await c.from('activities').update({'is_active': active}).eq('id', id);
  }
}

class _Signed {
  final String url;
  final DateTime expires;
  _Signed(this.url, this.expires);
}
