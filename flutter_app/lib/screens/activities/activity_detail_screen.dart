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

class ActivityDetailScreen extends StatefulWidget {
  final String activityId;
  const ActivityDetailScreen({super.key, required this.activityId});
  @override
  State<ActivityDetailScreen> createState() => _ActivityDetailScreenState();
}

class _ActivityDetailScreenState extends State<ActivityDetailScreen> {
  bool _busy = false;

  /// Splits "1) first. 2) second." into steps without regex backtracking.
  static List<String> _steps(String text) {
    final out = <String>[];
    final buf = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final ch = text.codeUnitAt(i);
      final isStep = ch >= 48 && ch <= 57 && i + 1 < text.length && text[i + 1] == ')' && (i == 0 || text[i - 1] == ' ' || text[i - 1] == '\n');
      if (isStep) {
        if (buf.toString().trim().isNotEmpty) out.add(buf.toString().trim());
        buf.clear();
        i++;
      } else {
        buf.write(text[i]);
      }
    }
    if (buf.toString().trim().isNotEmpty) out.add(buf.toString().trim());
    return out;
  }

  Future<void> _complete(Activity a) async {
    final noteCtrl = TextEditingController();
    int rating = 0;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(ctx.t('mark_done'), style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(ctx.t('how_was_it')),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  iconSize: 34,
                  onPressed: () => setS(() => rating = rating == i ? 0 : i),
                  icon: Icon(i <= rating ? Icons.star : Icons.star_border, color: AppColors.gold),
                ),
            ]),
            TextField(controller: noteCtrl, maxLength: 500, maxLines: 3, decoration: InputDecoration(labelText: ctx.t('note_optional'))),
            const SizedBox(height: 8),
            PrimaryButton(label: ctx.t('save'), icon: Icons.check, onPressed: () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final saved = await context.read<ContentController>().complete(a, context.read<CoupleController>().coupleId, note: note, rating: rating == 0 ? null : rating);
      if (!mounted) return;
      showSnack(context, saved ? context.t('marked_done') : context.t('saved_offline'));
      context.read<ProgressController>().load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report(Activity a) async {
    String reason = 'inappropriate';
    final details = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(ctx.t('report_content'), style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final r in const ['inappropriate', 'wrong_translation', 'inaccurate', 'other'])
                ChoiceChip(label: Text(ctx.t('reason_$r')), selected: reason == r, onSelected: (_) => setS(() => reason = r)),
            ]),
            const SizedBox(height: 12),
            TextField(controller: details, maxLength: 1000, maxLines: 3, decoration: InputDecoration(labelText: ctx.t('details_optional'))),
            const SizedBox(height: 8),
            PrimaryButton(label: ctx.t('send_report'), onPressed: () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    );
    final text = details.text.trim();
    details.dispose();
    if (ok != true || !mounted) return;
    try {
      await context.read<Api>().report(activityId: a.id, reason: reason, details: text);
      if (mounted) showSnack(context, context.t('report_sent'));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentController>();
    final a = content.actById[widget.activityId];
    final lang = context.lang;
    if (a == null) {
      return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.search_off, title: context.t('not_found')));
    }
    final cat = content.catById[a.categoryId];
    final color = hexColor(cat?.color ?? '#8E3B5A');
    final fav = content.isFavActivity(a.id);
    final times = content.completedCount(a.id);
    final steps = _steps(a.instr(lang));

    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 230,
          actions: [
            IconButton(
              icon: Icon(fav ? Icons.favorite : Icons.favorite_border),
              onPressed: () async {
                try {
                  await content.toggleFavActivity(a.id);
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
            IconButton(icon: const Icon(Icons.flag_outlined), tooltip: context.t('report_content'), onPressed: () => _report(a)),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: CategoryArt(color: color, icon: iconFor(cat?.icon ?? 'favorite'), imagePath: a.imagePath ?? cat?.imagePath, radius: 0, height: 300),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.all(20),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (cat != null) Pill(cat.name(lang), icon: iconFor(cat.icon), color: color),
                Pill('${a.minutes} ${context.t('min')}', icon: Icons.schedule),
                if (a.difficulty != null) Pill(context.t(a.difficulty == 1 ? 'easy' : (a.difficulty == 2 ? 'medium' : 'deep')), icon: Icons.signal_cellular_alt),
                if (times > 0) Pill(context.t('done_n_times', {'n': '$times'}), icon: Icons.check, color: AppColors.teal),
              ]),
              const SizedBox(height: 16),
              Text(a.title(lang), style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 10),
              Text(a.desc(lang), style: const TextStyle(fontSize: 16, height: 1.5)),
              SectionTitle(context.t('how_to')),
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CircleAvatar(radius: 14, backgroundColor: color, child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800))),
                    const SizedBox(width: 12),
                    Expanded(child: Padding(padding: const EdgeInsets.only(top: 3), child: Text(steps[i].trim(), style: const TextStyle(fontSize: 15.5, height: 1.4)))),
                  ]),
                ),
              if (cat?.slug == 'intimacy_education')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(context.t('adults_note'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.fade(0.6))),
                ),
              const SizedBox(height: 90),
            ]),
          ),
        ),
      ]),
      bottomSheet: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: SafeArea(top: false, child: PrimaryButton(label: context.t('mark_done'), icon: Icons.check_circle_outline, loading: _busy, onPressed: () => _complete(a))),
      ),
    );
  }
}
