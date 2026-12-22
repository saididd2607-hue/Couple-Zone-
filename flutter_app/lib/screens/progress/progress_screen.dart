import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../state/content_controller.dart';
import '../../state/other_controllers.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pc = context.watch<ProgressController>();
    final content = context.watch<ContentController>();
    final p = pc.progress;
    final lang = context.lang;
    final maxCat = p.byCategory.values.fold<int>(1, (a, b) => a > b ? a : b);

    final milestones = <(String, int, int, IconData)>[
      (context.t('ms_first_activity'), p.total, 1, Icons.flag),
      (context.t('ms_10_activities'), p.total, 10, Icons.local_activity),
      (context.t('ms_50_activities'), p.total, 50, Icons.emoji_events),
      (context.t('ms_100_activities'), p.total, 100, Icons.military_tech),
      (context.t('ms_streak_3'), p.longest, 3, Icons.local_fire_department),
      (context.t('ms_streak_7'), p.longest, 7, Icons.local_fire_department),
      (context.t('ms_streak_30'), p.longest, 30, Icons.whatshot),
      (context.t('ms_first_memory'), p.memories, 1, Icons.photo_camera),
      (context.t('ms_10_memories'), p.memories, 10, Icons.photo_album),
      (context.t('ms_10_favorites'), p.favorites, 10, Icons.favorite),
    ];

    final recent = content.completions.take(8).toList();

    return Scaffold(
      appBar: AppBar(title: Text(context.t('progress'))),
      body: pc.loading && p.total == 0 && pc.error == null
          ? const LoadingView()
          : RefreshIndicator(
              onRefresh: pc.load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                if (pc.error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(errText(context, pc.error!), style: TextStyle(color: Theme.of(context).colorScheme.error))),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(gradient: AppColors.hero, borderRadius: BorderRadius.circular(28)),
                  child: Row(children: [
                    const Icon(Icons.local_fire_department, size: 56, color: Color(0xFFFFC27A)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${p.streak}', style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w900, height: 1)),
                        Text(context.t('day_streak'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(context.t('longest_n', {'n': '${p.longest}'}), style: TextStyle(color: Colors.white.fade(0.8), fontSize: 12.5)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.7,
                  children: [
                    _Tile(Icons.check_circle, '${p.total}', context.t('completed'), AppColors.teal),
                    _Tile(Icons.calendar_view_week, '${p.last7}', context.t('last_7_days'), const Color(0xFFD1802F)),
                    _Tile(Icons.diversity_1, '${p.couple}', context.t('together_completed'), AppColors.wine),
                    _Tile(Icons.explore, '${p.unique}/${content.activities.length}', context.t('explored'), const Color(0xFF5B4B8A)),
                  ],
                ),
                SectionTitle(context.t('by_category')),
                if (p.byCategory.isEmpty)
                  Text(context.t('no_progress_yet'))
                else
                  for (final c in content.categories)
                    if ((p.byCategory[c.slug] ?? 0) > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(children: [
                          Icon(iconFor(c.icon), color: hexColor(c.color), size: 20),
                          const SizedBox(width: 10),
                          SizedBox(width: 120, child: Text(c.name(lang), maxLines: 1, overflow: TextOverflow.ellipsis)),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(value: (p.byCategory[c.slug] ?? 0) / maxCat, minHeight: 10, color: hexColor(c.color), backgroundColor: hexColor(c.color).fade(0.15)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('${p.byCategory[c.slug]}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        ]),
                      ),
                SectionTitle(context.t('milestones')),
                for (final m in milestones) _MilestoneRow(title: m.$1, value: m.$2, target: m.$3, icon: m.$4),
                SectionTitle(context.t('recent_activity')),
                if (recent.isEmpty)
                  Text(context.t('no_progress_yet'))
                else
                  for (final c in recent) _RecentRow(c: c, content: content, lang: lang),
              ]),
            ),
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String value, label;
  final Color color;
  const _Tile(this.icon, this.value, this.label, this.color);
  @override
  Widget build(BuildContext context) => AppCard(
        child: Row(children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
            ]),
          ),
        ]),
      );
}

class _MilestoneRow extends StatelessWidget {
  final String title;
  final int value, target;
  final IconData icon;
  const _MilestoneRow({required this.title, required this.value, required this.target, required this.icon});
  @override
  Widget build(BuildContext context) {
    final done = value >= target;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          CircleAvatar(backgroundColor: done ? AppColors.gold : Theme.of(context).colorScheme.onSurface.fade(0.1), child: Icon(done ? icon : Icons.lock_outline, color: done ? Colors.white : null)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: (value / target).clamp(0.0, 1.0), minHeight: 6, color: AppColors.gold, backgroundColor: AppColors.gold.fade(0.18))),
            ]),
          ),
          const SizedBox(width: 10),
          Text('${value > target ? target : value}/$target', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
        ]),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  final Completion c;
  final ContentController content;
  final String lang;
  const _RecentRow({required this.c, required this.content, required this.lang});
  @override
  Widget build(BuildContext context) {
    final Activity? a = content.actById[c.activityId];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.check_circle, color: AppColors.teal),
      title: Text(a?.title(lang) ?? '-'),
      subtitle: Text(fmtDate(c.at, lang)),
    );
  }
}
