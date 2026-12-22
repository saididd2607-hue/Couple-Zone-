import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/api.dart';
import '../../state/content_controller.dart';
import '../../state/couple_controller.dart';
import '../../state/other_controllers.dart';
import '../activities/activity_detail_screen.dart';
import '../couple/couple_screen.dart';
import 'memory_challenge_screen.dart';
import 'partner_game_screen.dart';

class _GameDef {
  final String type; // session type or 'daily'
  final IconData icon;
  final Color color;
  final bool needsPartner;
  const _GameDef(this.type, this.icon, this.color, this.needsPartner);
}

const _games = [
  _GameDef('would_you_rather', Icons.compare_arrows, Color(0xFFB03A5B), true),
  _GameDef('truth_or_dare', Icons.local_fire_department, Color(0xFFB9553A), true),
  _GameDef('who_knows', Icons.psychology_alt, Color(0xFF5B4B8A), true),
  _GameDef('guess_my_answer', Icons.help_center, Color(0xFF3F7C85), true),
  _GameDef('memory_challenge', Icons.grid_view, Color(0xFF2F6F5E), false),
  _GameDef('romantic_questions', Icons.favorite, Color(0xFF7B2D4E), true),
  _GameDef('daily', Icons.today, Color(0xFFD1802F), false),
];

/// Which content rows feed each session type.
List<List<String>> buildRounds(String type, ContentController c, int n) {
  if (type == 'truth_or_dare') {
    final t = c.gamesOfType('truth')..shuffle();
    final d = c.gamesOfType('dare')..shuffle();
    if (t.isEmpty || d.isEmpty) return [];
    return List.generate(n, (i) => [t[i % t.length].id, d[i % d.length].id]);
  }
  const key = {
    'would_you_rather': 'would_you_rather',
    'who_knows': 'who_knows',
    'guess_my_answer': 'guess_my_answer',
    'romantic_questions': 'romantic_question',
  };
  final pool = c.gamesOfType(key[type]!)..shuffle();
  return pool.take(n).map((g) => [g.id]).toList();
}

class GamesHubScreen extends StatefulWidget {
  const GamesHubScreen({super.key});
  @override
  State<GamesHubScreen> createState() => _GamesHubScreenState();
}

class _GamesHubScreenState extends State<GamesHubScreen> {
  List<GameSession> _active = [];
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _loadActive();
  }

  Future<void> _loadActive() async {
    try {
      final l = await context.read<Api>().fetchSessions(activeOnly: true, limit: 10);
      if (mounted) setState(() => _active = l.where((s) => s.gameType != 'memory_challenge').toList());
    } catch (_) {}
  }

  Future<void> _open(_GameDef g) async {
    final couple = context.read<CoupleController>();
    final go = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(width: 52, height: 52, decoration: BoxDecoration(color: g.color, borderRadius: BorderRadius.circular(16)), child: Icon(g.icon, color: Colors.white)),
              const SizedBox(width: 14),
              Expanded(child: Text(ctx.t('game_${g.type}'), style: Theme.of(ctx).textTheme.titleLarge)),
            ]),
            const SizedBox(height: 16),
            Text(ctx.t('how_to_play'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(ctx.t('howto_${g.type}'), style: const TextStyle(height: 1.45)),
            if (g.needsPartner) ...[
              const SizedBox(height: 10),
              Text(ctx.t('needs_partner_note'), style: TextStyle(fontSize: 12.5, color: Theme.of(ctx).colorScheme.onSurface.fade(0.65))),
            ],
            const SizedBox(height: 18),
            PrimaryButton(label: ctx.t('start'), icon: Icons.play_arrow, onPressed: () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    );
    if (go != true || !mounted) return;

    if (g.type == 'daily') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const DailyChallengeScreen()));
      return;
    }
    if (g.type == 'memory_challenge') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MemoryChallengeScreen()));
      return;
    }
    if (!couple.connected) {
      final link = await confirm(context, title: context.t('partner_needed'), message: context.t('partner_needed_msg'), confirmLabel: context.t('open_couple'));
      if (link && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => const CoupleScreen()));
      return;
    }
    setState(() => _starting = true);
    try {
      final content = context.read<ContentController>();
      final rounds = buildRounds(g.type, content, g.type == 'truth_or_dare' ? 10 : 8);
      if (rounds.isEmpty) throw StateError('no content');
      final s = await context.read<Api>().createSession(couple.coupleId!, g.type, rounds);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => PartnerGameScreen(sessionId: s.id)));
      _loadActive();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      RefreshIndicator(
        onRefresh: _loadActive,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          Text(context.t('games_sub'), style: TextStyle(color: Theme.of(context).colorScheme.onSurface.fade(0.75))),
          if (_active.isNotEmpty) ...[
            SectionTitle(context.t('continue_game')),
            for (final s in _active)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  color: AppColors.teal.fade(0.1),
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => PartnerGameScreen(sessionId: s.id)));
                    _loadActive();
                  },
                  child: Row(children: [
                    const Icon(Icons.play_circle_fill, color: AppColors.teal, size: 30),
                    const SizedBox(width: 12),
                    Expanded(child: Text(context.t('game_${s.gameType}'), style: const TextStyle(fontWeight: FontWeight.w800))),
                    Text('${s.currentRound + 1}/${s.rounds.length}'),
                    const Icon(Icons.chevron_right),
                  ]),
                ),
              ),
          ],
          SectionTitle(context.t('all_games')),
          for (var i = 0; i < _games.length; i++)
            FadeIn(
              delayMs: i * 40,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: _starting ? null : () => _open(_games[i]),
                  child: Stack(children: [
                    Positioned.fill(child: CategoryArt(color: _games[i].color, icon: _games[i].icon, radius: 24)),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(children: [
                        Icon(_games[i].icon, color: Colors.white, size: 38),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(context.t('game_${_games[i].type}'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 3),
                            Text(context.t('gdesc_${_games[i].type}'), style: TextStyle(color: Colors.white.fade(0.9), fontSize: 13)),
                          ]),
                        ),
                        const Icon(Icons.chevron_right, color: Colors.white),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      if (_starting) Positioned.fill(child: ColoredBox(color: Colors.black26, child: const LoadingView())),
    ]);
  }
}

class DailyChallengeScreen extends StatelessWidget {
  const DailyChallengeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentController>();
    final couple = context.watch<CoupleController>();
    final progress = context.watch<ProgressController>().progress;
    final seed = couple.coupleId ?? context.read<Api>().uid ?? 'solo';
    final a = content.dailyChallenge(seed);
    final lang = context.lang;
    final done = a != null && content.doneToday(a.id);
    return Scaffold(
      appBar: AppBar(title: Text(context.t('game_daily'))),
      body: a == null
          ? const LoadingView()
          : ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(gradient: AppColors.hero, borderRadius: BorderRadius.circular(26)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Pill(fmtDate(DateTime.now(), lang), icon: Icons.today, color: Colors.white),
                  const SizedBox(height: 14),
                  Text(a.title(lang), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(a.desc(lang), style: TextStyle(color: Colors.white.fade(0.92), fontSize: 15.5, height: 1.45)),
                ]),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: AppCard(child: Column(children: [const Icon(Icons.local_fire_department, color: Color(0xFFD1802F)), Text('${progress.streak}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)), Text(context.t('day_streak'), style: const TextStyle(fontSize: 12))]))),
                const SizedBox(width: 12),
                Expanded(child: AppCard(child: Column(children: [const Icon(Icons.emoji_events, color: AppColors.gold), Text('${progress.longest}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)), Text(context.t('longest_streak'), style: const TextStyle(fontSize: 12))]))),
              ]),
              const SizedBox(height: 14),
              Text(context.t('same_for_both'), style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurface.fade(0.65))),
              const SizedBox(height: 18),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ActivityDetailScreen(activityId: a.id))),
                child: Text(context.t('see_instructions')),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: done ? context.t('done_today') : context.t('mark_done'),
                icon: done ? Icons.check_circle : Icons.check_circle_outline,
                onPressed: done
                    ? null
                    : () async {
                        try {
                          final saved = await content.complete(a, couple.coupleId);
                          if (!context.mounted) return;
                          showSnack(context, saved ? context.t('marked_done') : context.t('saved_offline'));
                          context.read<ProgressController>().load();
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      },
              ),
            ]),
    );
  }
}
