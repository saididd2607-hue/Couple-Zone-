import 'dart:convert';

DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());
DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());

class LText {
  final String en;
  final String sw;
  const LText(this.en, this.sw);
  String of(String lang) => lang == 'sw' && sw.isNotEmpty ? sw : en;
}

class Category {
  final String id, slug, nameEn, nameSw, icon, color;
  final String? imagePath;
  final int sortOrder;
  final bool isActive;
  const Category({
    required this.id,
    required this.slug,
    required this.nameEn,
    required this.nameSw,
    required this.icon,
    required this.color,
    this.imagePath,
    this.sortOrder = 0,
    this.isActive = true,
  });
  String name(String lang) => lang == 'sw' ? nameSw : nameEn;
  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'] as String,
        slug: j['slug'] as String,
        nameEn: j['name_en'] as String,
        nameSw: j['name_sw'] as String,
        icon: (j['icon'] ?? 'favorite') as String,
        color: (j['color'] ?? '#8E3B5A') as String,
        imagePath: j['image_path'] as String?,
        sortOrder: (j['sort_order'] ?? 0) as int,
        isActive: (j['is_active'] ?? true) as bool,
      );
  Map<String, dynamic> toJson() => {
        'id': id,
        'slug': slug,
        'name_en': nameEn,
        'name_sw': nameSw,
        'icon': icon,
        'color': color,
        'image_path': imagePath,
        'sort_order': sortOrder,
        'is_active': isActive,
      };
}

class Activity {
  final String id, categoryId, titleEn, titleSw, descEn, descSw, instrEn, instrSw;
  final String? slug, imagePath;
  final int minutes;
  final int? difficulty;
  final bool isActive;
  const Activity({
    required this.id,
    required this.categoryId,
    required this.titleEn,
    required this.titleSw,
    required this.descEn,
    required this.descSw,
    required this.instrEn,
    required this.instrSw,
    required this.minutes,
    this.slug,
    this.difficulty,
    this.imagePath,
    this.isActive = true,
  });
  String title(String l) => l == 'sw' ? titleSw : titleEn;
  String desc(String l) => l == 'sw' ? descSw : descEn;
  String instr(String l) => l == 'sw' ? instrSw : instrEn;
  factory Activity.fromJson(Map<String, dynamic> j) => Activity(
        id: j['id'] as String,
        slug: j['slug'] as String?,
        categoryId: j['category_id'] as String,
        titleEn: j['title_en'] as String,
        titleSw: j['title_sw'] as String,
        descEn: j['description_en'] as String,
        descSw: j['description_sw'] as String,
        instrEn: (j['instructions_en'] ?? '') as String,
        instrSw: (j['instructions_sw'] ?? '') as String,
        minutes: (j['duration_minutes'] ?? 15) as int,
        difficulty: j['difficulty'] as int?,
        imagePath: j['image_path'] as String?,
        isActive: (j['is_active'] ?? true) as bool,
      );
  Map<String, dynamic> toJson() => {
        'id': id,
        'slug': slug,
        'category_id': categoryId,
        'title_en': titleEn,
        'title_sw': titleSw,
        'description_en': descEn,
        'description_sw': descSw,
        'instructions_en': instrEn,
        'instructions_sw': instrSw,
        'duration_minutes': minutes,
        'difficulty': difficulty,
        'image_path': imagePath,
        'is_active': isActive,
      };
}

class GameItem {
  final String id, type, textEn, textSw;
  final List<LText> options;
  const GameItem({
    required this.id,
    required this.type,
    required this.textEn,
    required this.textSw,
    this.options = const [],
  });
  String text(String l) => l == 'sw' ? textSw : textEn;
  factory GameItem.fromJson(Map<String, dynamic> j) {
    final raw = j['options'];
    List<dynamic> list = const [];
    if (raw is List) list = raw;
    if (raw is String) list = jsonDecode(raw) as List<dynamic>;
    return GameItem(
      id: j['id'] as String,
      type: j['game_type'] as String,
      textEn: j['text_en'] as String,
      textSw: j['text_sw'] as String,
      options: list
          .map((o) => LText((o as Map)['en'] as String, o['sw'] as String))
          .toList(),
    );
  }
  Map<String, dynamic> toJson() => {
        'id': id,
        'game_type': type,
        'text_en': textEn,
        'text_sw': textSw,
        'options': options.map((o) => {'en': o.en, 'sw': o.sw}).toList(),
      };
}

class Profile {
  final String id;
  final String displayName;
  final String? avatarPath, relationshipStatus, bio;
  final DateTime? birthday, anniversary;
  const Profile({
    required this.id,
    this.displayName = '',
    this.avatarPath,
    this.relationshipStatus,
    this.bio,
    this.birthday,
    this.anniversary,
  });
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        displayName: (j['display_name'] ?? '') as String,
        avatarPath: j['avatar_path'] as String?,
        relationshipStatus: j['relationship_status'] as String?,
        bio: j['bio'] as String?,
        birthday: _date(j['birthday']),
        anniversary: _date(j['anniversary']),
      );
}

class Couple {
  final String id, name, status;
  final DateTime? anniversary;
  final DateTime createdAt;
  const Couple({required this.id, required this.name, required this.status, required this.createdAt, this.anniversary});
  factory Couple.fromJson(Map<String, dynamic> j) => Couple(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        status: (j['status'] ?? 'active') as String,
        anniversary: _date(j['anniversary']),
        createdAt: _dt(j['created_at']) ?? DateTime.now(),
      );
}

class Member {
  final Profile profile;
  final String role;
  const Member(this.profile, this.role);
}

class Invite {
  final String id, code, status;
  final DateTime expiresAt;
  const Invite({required this.id, required this.code, required this.status, required this.expiresAt});
  factory Invite.fromJson(Map<String, dynamic> j) => Invite(
        id: j['id'] as String,
        code: j['code'] as String,
        status: j['status'] as String,
        expiresAt: _dt(j['expires_at']) ?? DateTime.now(),
      );
}

class Memory {
  final String id, coupleId, createdBy, title;
  final String? caption, mediaPath;
  final DateTime date;
  final bool isFavorite;
  const Memory({
    required this.id,
    required this.coupleId,
    required this.createdBy,
    required this.title,
    required this.date,
    this.caption,
    this.mediaPath,
    this.isFavorite = false,
  });
  factory Memory.fromJson(Map<String, dynamic> j) => Memory(
        id: j['id'] as String,
        coupleId: j['couple_id'] as String,
        createdBy: j['created_by'] as String,
        title: j['title'] as String,
        caption: j['caption'] as String?,
        mediaPath: j['media_path'] as String?,
        date: _date(j['memory_date']) ?? DateTime.now(),
        isFavorite: (j['is_favorite'] ?? false) as bool,
      );
  Memory copyWith({bool? isFavorite}) => Memory(
        id: id,
        coupleId: coupleId,
        createdBy: createdBy,
        title: title,
        date: date,
        caption: caption,
        mediaPath: mediaPath,
        isFavorite: isFavorite ?? this.isFavorite,
      );
}

class AppNotification {
  final String id, type;
  final Map<String, dynamic> data;
  final bool isRead;
  final DateTime createdAt;
  const AppNotification({
    required this.id,
    required this.type,
    required this.data,
    required this.isRead,
    required this.createdAt,
  });
  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as String,
        type: j['type'] as String,
        data: Map<String, dynamic>.from((j['data'] ?? {}) as Map),
        isRead: (j['is_read'] ?? false) as bool,
        createdAt: _dt(j['created_at']) ?? DateTime.now(),
      );
}

class UserSettings {
  final String language, theme, dailyTime;
  final bool notifyDaily, notifyPartner, notifyInvites;
  const UserSettings({
    this.language = 'en',
    this.theme = 'system',
    this.dailyTime = '20:00',
    this.notifyDaily = true,
    this.notifyPartner = true,
    this.notifyInvites = true,
  });
  UserSettings copyWith({
    String? language,
    String? theme,
    String? dailyTime,
    bool? notifyDaily,
    bool? notifyPartner,
    bool? notifyInvites,
  }) =>
      UserSettings(
        language: language ?? this.language,
        theme: theme ?? this.theme,
        dailyTime: dailyTime ?? this.dailyTime,
        notifyDaily: notifyDaily ?? this.notifyDaily,
        notifyPartner: notifyPartner ?? this.notifyPartner,
        notifyInvites: notifyInvites ?? this.notifyInvites,
      );
  factory UserSettings.fromJson(Map<String, dynamic> j) {
    final t = (j['daily_time'] ?? '20:00') as String;
    return UserSettings(
      language: (j['language'] ?? 'en') as String,
      theme: (j['theme'] ?? 'system') as String,
      dailyTime: t.length >= 5 ? t.substring(0, 5) : '20:00',
      notifyDaily: (j['notify_daily'] ?? true) as bool,
      notifyPartner: (j['notify_partner'] ?? true) as bool,
      notifyInvites: (j['notify_invites'] ?? true) as bool,
    );
  }
  Map<String, dynamic> toJson(String userId) => {
        'user_id': userId,
        'language': language,
        'theme': theme,
        'daily_time': dailyTime,
        'notify_daily': notifyDaily,
        'notify_partner': notifyPartner,
        'notify_invites': notifyInvites,
      };
}

class GameSession {
  final String id, coupleId, gameType, createdBy, status;
  final List<List<String>> rounds;
  final int currentRound;
  final Map<String, dynamic> meta;
  final DateTime createdAt;
  const GameSession({
    required this.id,
    required this.coupleId,
    required this.gameType,
    required this.createdBy,
    required this.status,
    required this.rounds,
    required this.currentRound,
    required this.meta,
    required this.createdAt,
  });
  factory GameSession.fromJson(Map<String, dynamic> j) {
    final raw = j['rounds'];
    final list = raw is String ? jsonDecode(raw) as List<dynamic> : (raw as List<dynamic>? ?? []);
    final m = j['meta'];
    return GameSession(
      id: j['id'] as String,
      coupleId: j['couple_id'] as String,
      gameType: j['game_type'] as String,
      createdBy: j['created_by'] as String,
      status: (j['status'] ?? 'active') as String,
      rounds: list.map((r) => List<String>.from((r as Map)['ids'] as List)).toList(),
      currentRound: (j['current_round'] ?? 0) as int,
      meta: m is Map ? Map<String, dynamic>.from(m) : <String, dynamic>{},
      createdAt: _dt(j['created_at']) ?? DateTime.now(),
    );
  }
  bool get finished => status != 'active';
}

class GameAnswer {
  final String id, sessionId, userId, kind, value;
  final int round;
  const GameAnswer({
    required this.id,
    required this.sessionId,
    required this.round,
    required this.userId,
    required this.kind,
    required this.value,
  });
  factory GameAnswer.fromJson(Map<String, dynamic> j) => GameAnswer(
        id: j['id'] as String,
        sessionId: j['session_id'] as String,
        round: j['round_index'] as int,
        userId: j['user_id'] as String,
        kind: j['kind'] as String,
        value: (j['value'] ?? '') as String,
      );
}

class Progress {
  final int total, unique, last7, couple, streak, longest, favorites, memories;
  final Map<String, int> byCategory;
  const Progress({
    this.total = 0,
    this.unique = 0,
    this.last7 = 0,
    this.couple = 0,
    this.streak = 0,
    this.longest = 0,
    this.favorites = 0,
    this.memories = 0,
    this.byCategory = const {},
  });
  factory Progress.fromJson(Map<String, dynamic> j) => Progress(
        total: (j['total_completed'] ?? 0) as int,
        unique: (j['unique_completed'] ?? 0) as int,
        last7: (j['completed_7d'] ?? 0) as int,
        couple: (j['couple_completed'] ?? 0) as int,
        streak: (j['current_streak'] ?? 0) as int,
        longest: (j['longest_streak'] ?? 0) as int,
        favorites: (j['favorites'] ?? 0) as int,
        memories: (j['memories'] ?? 0) as int,
        byCategory: ((j['by_category'] ?? {}) as Map).map((k, v) => MapEntry(k as String, (v as num).toInt())),
      );
}

class Completion {
  final String activityId;
  final DateTime at;
  const Completion(this.activityId, this.at);
}

class ReportRow {
  final String id, reason, status;
  final String? activityId, gameId, details, targetLabel;
  final DateTime createdAt;
  const ReportRow({
    required this.id,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.activityId,
    this.gameId,
    this.details,
    this.targetLabel,
  });
  factory ReportRow.fromJson(Map<String, dynamic> j) {
    final a = j['activities'];
    final g = j['games'];
    return ReportRow(
      id: j['id'] as String,
      reason: j['reason'] as String,
      status: j['status'] as String,
      details: j['details'] as String?,
      activityId: j['activity_id'] as String?,
      gameId: j['game_id'] as String?,
      createdAt: _dt(j['created_at']) ?? DateTime.now(),
      targetLabel: a is Map ? a['title_en'] as String? : (g is Map ? g['text_en'] as String? : null),
    );
  }
}
