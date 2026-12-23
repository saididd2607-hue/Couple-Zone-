import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/api.dart';
import '../../state/auth_controller.dart';
import '../../state/content_controller.dart';
import '../../state/couple_controller.dart';
import '../../state/other_controllers.dart';
import '../activities/activity_detail_screen.dart';
import '../couple/couple_screen.dart';
import '../games/partner_game_screen.dart';
import '../progress/progress_screen.dart';

class HomeScreen extends StatefulWidget {
  final void Function(int) onNavigate;
  const HomeScreen({super.key, required this.onNavigate});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  GameSession? _active;

  @override
  void initState() {
    super.initState();
    _loadActive();
  }

  Future<void> _loadActive() async {
    try {
      final l = await context.read<Api>().fetchSessions(activeOnly: true, limit: 1);
      if (mounted) setState(() => _active = l.isEmpty || l.first.gameType == 'memory_challenge' ? null : l.first);
    } catch (_) {}
  }

  Future<void> _refresh() async {
    await Future.wait([
      context.read<ContentController>().load(),
      context.read<CoupleController>().load(silent: true),
      context.read<ProgressController>().load(),
      _loadActive(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final couple = context.watch<CoupleController>();
    final content = context.watch<ContentController>();
    final progress = context.watch<ProgressController>().progress;
    final lang = context.lang;
    final seed = couple.coupleId ?? auth.userId ?? 'solo';
    final daily = content.dailyChallenge(seed);
    final today = DateTime.now();
    final dayKey = today.year * 10000 + today.month * 100 + today.day;
    final recommended = (content.activities.toList()..shuffle(Random(dayKey))).take(8).toList();

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          FadeIn(child: _Hero(name: auth.displayName, couple: couple, streak: progress.streak)),
          if (couple.status != ConnectionStatus.connected)
            FadeIn(
              delayMs: 80,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: AppCard(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoupleScreen())),
                  child: Row(children: [
                    const Icon(Icons.link, size: 30, color: AppColors.wine),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(couple.hasSpace ? context.t('invite_partner') : context.t('connect_partner'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 2),
                        Text(couple.hasSpace ? context.t('waiting_partner_sub') : context.t('connect_partner_sub'), style: TextStyle(color: Theme.of(context).colorScheme.onSurface.fade(0.7))),
                      ]),
                    ),
                    const Icon(Icons.chevron_right),
                  ]),
                ),
              ),
            ),
          if (_active != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: AppCard(
                color: AppColors.teal.fade(0.12),
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => PartnerGameScreen(sessionId: _active!.id)));
                  _loadActive();
                },
                child: Row(children: [
                  const Icon(Icons.play_circle_fill, size: 32, color: AppColors.teal),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(context.t('continue_game'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(context.t('game_${_active!.gameType}'), style: TextStyle(color: Theme.of(context).colorScheme.onSurface.fade(0.7))),
                    ]),
                  ),
                  const Icon(Icons.chevron_right),
                ]),
              ),
            ),
          SectionTitle(context.t('daily_challenge')),
          if (daily == null)
            const SizedBox(height: 120, child: LoadingView())
          else
            _DailyCard(activity: daily),
          SectionTitle(context.t('quick_actions')),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.45,
            children: [
              _Quick(icon: Icons.grid_view_rounded, label: context.t('nav_activities'), color: const Color(0xFFB03A5B), onTap: () => widget.onNavigate(1)),
              _Quick(icon: Icons.auto_awesome, label: context.t('nav_surprise'), color: const Color(0xFFD1802F), onTap: () => widget.onNavigate(2)),
              _Quick(icon: Icons.sports_esports, label: context.t('nav_games'), color: const Color(0xFF3F7C85), onTap: () => widget.onNavigate(3)),
              _Quick(icon: Icons.photo_album, label: context.t('nav_memories'), color: const Color(0xFF6D3B6B), onTap: () => widget.onNavigate(4)),
            ],
          ),
          SectionTitle(
            context.t('your_progress'),
            trailing: TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProgressScreen())), child: Text(context.t('see_all'))),
          ),
          Row(children: [
            Expanded(child: _Stat(icon: Icons.local_fire_department, value: '${progress.streak}', label: context.t('day_streak'), color: const Color(0xFFD1802F))),
            const SizedBox(width: 12),
            Expanded(child: _Stat(icon: Icons.check_circle, value: '${progress.total}', label: context.t('completed'), color: AppColors.teal)),
            const SizedBox(width: 12),
            Expanded(child: _Stat(icon: Icons.favorite, value: '${progress.favorites}', label: context.t('favorites'), color: AppColors.wine)),
          ]),
          SectionTitle(context.t('for_you')),
          SizedBox(
            height: 190,
            child: content.activities.isEmpty
                ? const LoadingView()
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: recommended.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => _MiniActivity(activity: recommended[i], lang: lang),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final String name;
  final CoupleController couple;
  final int streak;
  const _Hero({required this.name, required this.couple, required this.streak});
  @override
  Widget build(BuildContext context) {
    final partner = couple.partner;
    final status = switch (couple.status) {
      ConnectionStatus.connected => context.t('connected_with', {'name': partner?.profile.displayName ?? ''}),
      ConnectionStatus.waiting => context.t('status_waiting'),
      ConnectionStatus.none => context.t('status_none'),
    };
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppColors.hero,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [BoxShadow(color: AppColors.plum.fade(0.35), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(context.t('hello_name', {'name': name}), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(context.t('home_sub'), style: TextStyle(color: Colors.white.fade(0.85))),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _chip(Icons.favorite, status),
          if (streak > 0) _chip(Icons.local_fire_department, context.t('streak_days', {'n': '$streak'})),
        ]),
      ]),
    );
  }

  Widget _chip(IconData i, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: Colors.white.fade(0.16), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, color: Colors.white, size: 16),
          const SizedBox(width: 6),
          Flexible(child: Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13))),
        ]),
      );
}

class _DailyCard extends StatelessWidget {
  final Activity activity;
  const _DailyCard({required this.activity});
  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentController>();
    final cat = content.catById[activity.categoryId];
    final lang = context.lang;
    final done = content.doneToday(activity.id);
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ActivityDetailScreen(activityId: activity.id))),
      child: Column(children: [
        CategoryArt(color: hexColor(cat?.color ?? '#8E3B5A'), icon: iconFor(cat?.icon ?? 'favorite'), imagePath: activity.imagePath ?? cat?.imagePath, height: 120, radius: 22),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(activity.title(lang), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                const SizedBox(height: 4),
                Text(activity.desc(lang), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.fade(0.75))),
              ]),
            ),
            const SizedBox(width: 10),
            done ? Pill(context.t('done_today'), icon: Icons.check, color: AppColors.teal) : Pill('${activity.minutes} ${context.t('min')}', icon: Icons.schedule),
          ]),
        ),
      ]),
    );
  }
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _Quick({required this.icon, required this.label, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Stack(children: [
          Positioned.fill(child: CategoryArt(color: color, icon: icon, radius: 22)),
          Positioned(
            left: 14,
            bottom: 12,
            child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
          ),
        ]),
      );
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value, label;
  final Color color;
  const _Stat({required this.icon, required this.value, required this.label, required this.color});
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(children: [
          Icon(icon, color: color),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurface.fade(0.7))),
        ]),
      );
}

class _MiniActivity extends StatelessWidget {
  final Activity activity;
  final String lang;
  const _MiniActivity({required this.activity, required this.lang});
  @override
  Widget build(BuildContext context) {
    final cat = context.read<ContentController>().catById[activity.categoryId];
    return SizedBox(
      width: 170,
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ActivityDetailScreen(activityId: activity.id))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CategoryArt(color: hexColor(cat?.color ?? '#8E3B5A'), icon: iconFor(cat?.icon ?? 'favorite'), imagePath: activity.imagePath ?? cat?.imagePath, height: 90, radius: 22),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(activity.title(lang), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
  }
}
