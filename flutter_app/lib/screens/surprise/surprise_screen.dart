import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/local_store.dart';
import '../../state/content_controller.dart';
import '../../state/couple_controller.dart';
import '../../state/other_controllers.dart';
import '../activities/activity_detail_screen.dart';
import '../home/home_shell.dart';

class _Pick {
  final Activity? activity;
  final GameItem? game;
  const _Pick.activity(Activity a)
      : activity = a,
        game = null;
  const _Pick.game(GameItem g)
      : game = g,
        activity = null;
  String get id => activity?.id ?? game!.id;
}

class SurpriseScreen extends StatefulWidget {
  const SurpriseScreen({super.key});
  @override
  State<SurpriseScreen> createState() => _SurpriseScreenState();
}

class _SurpriseScreenState extends State<SurpriseScreen> {
  static const _types = ['random', 'date', 'challenge', 'conversation', 'game'];
  static const _icons = {
    'random': Icons.auto_awesome,
    'date': Icons.restaurant,
    'challenge': Icons.emoji_events,
    'conversation': Icons.forum,
    'game': Icons.sports_esports,
  };
  String _type = 'random';
  _Pick? _pick;
  final _rng = Random();

  List<_Pick> _pool(ContentController c, String type) {
    List<_Pick> acts(List<String> slugs) => c.inCategories(slugs).map(_Pick.activity).toList();
    List<_Pick> games(List<String> types) => c.games.where((g) => types.contains(g.type)).map(_Pick.game).toList();
    switch (type) {
      case 'date':
        return acts(['date_night', 'romance']);
      case 'challenge':
        return acts(['couple_challenges', 'love_appreciation']);
      case 'conversation':
        return [...acts(['deep_conversations', 'communication']), ...games(['romantic_question'])];
      case 'game':
        return [...acts(['fun_games']), ...games(['truth', 'dare', 'would_you_rather', 'guess_my_answer'])];
      default:
        return c.activities.map(_Pick.activity).toList();
    }
  }

  /// Picks a suggestion that was not shown recently (history is kept per type
  /// on the device); when everything has been seen the history is reset.
  void _draw() {
    final c = context.read<ContentController>();
    final store = context.read<LocalStore>();
    final pool = _pool(c, _type);
    if (pool.isEmpty) return;
    var seen = store.surprisedIds(_type);
    var fresh = pool.where((p) => !seen.contains(p.id)).toList();
    if (fresh.isEmpty) {
      seen = _pick == null ? [] : [_pick!.id];
      fresh = pool.where((p) => !seen.contains(p.id)).toList();
      if (fresh.isEmpty) fresh = pool;
    }
    final p = fresh[_rng.nextInt(fresh.length)];
    seen = [...seen, p.id];
    store.saveSurprised(_type, seen);
    setState(() => _pick = p);
  }

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentController>();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      Text(context.t('surprise_sub'), style: TextStyle(color: Theme.of(context).colorScheme.onSurface.fade(0.75))),
      const SizedBox(height: 12),
      SizedBox(
        height: 44,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final t in _types)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: Icon(_icons[t], size: 16),
                label: Text(context.t('sp_$t')),
                selected: _type == t,
                onSelected: (_) => setState(() {
                  _type = t;
                  _pick = null;
                }),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(anim), child: child),
        ),
        child: _pick == null
            ? _Teaser(key: const ValueKey('teaser'), enabled: content.activities.isNotEmpty, onTap: _draw)
            : _SurpriseCard(key: ValueKey(_pick!.id), pick: _pick!),
      ),
      if (_pick != null) ...[
        const SizedBox(height: 16),
        PrimaryButton(label: context.t('another_surprise'), icon: Icons.auto_awesome, onPressed: _draw),
      ],
    ]);
  }
}

class _Teaser extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;
  const _Teaser({super.key, required this.enabled, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 360,
      decoration: BoxDecoration(gradient: AppColors.hero, borderRadius: BorderRadius.circular(32)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.auto_awesome, size: 72, color: Colors.white),
        const SizedBox(height: 16),
        Text(context.t('tap_surprise'), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 22),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.wine, minimumSize: const Size(200, 52)),
          onPressed: enabled ? onTap : null,
          child: Text(context.t('surprise_me'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
      ]),
    );
  }
}

class _SurpriseCard extends StatelessWidget {
  final _Pick pick;
  const _SurpriseCard({super.key, required this.pick});

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentController>();
    final lang = context.lang;
    final a = pick.activity;
    final g = pick.game;
    final cat = a == null ? null : content.catById[a.categoryId];
    final color = a != null ? hexColor(cat?.color ?? '#8E3B5A') : (g!.type == 'dare' ? const Color(0xFFB9553A) : AppColors.teal);
    final icon = a != null ? iconFor(cat?.icon ?? 'favorite') : (g!.type == 'dare' ? Icons.local_fire_department : Icons.casino);
    final fav = a != null ? content.isFavActivity(a.id) : content.isFavGame(g!.id);

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CategoryArt(color: color, icon: icon, imagePath: a?.imagePath ?? cat?.imagePath, height: 170, radius: 26),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (a != null) ...[
              Wrap(spacing: 8, children: [
                if (cat != null) Pill(cat.name(lang), icon: iconFor(cat.icon), color: color),
                Pill('${a.minutes} ${context.t('min')}', icon: Icons.schedule),
              ]),
              const SizedBox(height: 12),
              Text(a.title(lang), style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(a.desc(lang), style: const TextStyle(fontSize: 15.5, height: 1.45)),
            ] else ...[
              Pill(context.t('game_${g!.type}'), icon: Icons.sports_esports, color: color),
              const SizedBox(height: 12),
              Text(g.text(lang), style: Theme.of(context).textTheme.headlineSmall),
              for (var i = 0; i < g.options.length; i++)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CircleAvatar(radius: 12, backgroundColor: color, child: Text(String.fromCharCode(65 + i), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800))),
                    const SizedBox(width: 10),
                    Expanded(child: Text(g.options[i].of(lang), style: const TextStyle(fontSize: 15.5))),
                  ]),
                ),
            ],
            const SizedBox(height: 18),
            Row(children: [
              IconButton.filledTonal(
                icon: Icon(fav ? Icons.favorite : Icons.favorite_border),
                tooltip: context.t('favorite'),
                onPressed: () async {
                  try {
                    if (a != null) {
                      await content.toggleFavActivity(a.id);
                    } else {
                      await content.toggleFavGame(g!.id);
                    }
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
              ),
              const SizedBox(width: 10),
              if (a != null) ...[
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ActivityDetailScreen(activityId: a.id))),
                    child: Text(context.t('details')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    icon: const Icon(Icons.check),
                    label: Text(context.t('lets_do_it')),
                    onPressed: () async {
                      try {
                        final saved = await content.complete(a, context.read<CoupleController>().coupleId);
                        if (!context.mounted) return;
                        showSnack(context, saved ? context.t('marked_done') : context.t('saved_offline'));
                        context.read<ProgressController>().load();
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                    },
                  ),
                ),
              ] else
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    icon: const Icon(Icons.sports_esports),
                    label: Text(context.t('play_together')),
                    onPressed: () => context.findAncestorStateOfType<HomeShellState>()?.go(3),
                  ),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}
