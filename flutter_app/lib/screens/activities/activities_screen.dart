import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../state/content_controller.dart';
import 'activity_detail_screen.dart';

class ActivitiesScreen extends StatefulWidget {
  const ActivitiesScreen({super.key});
  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen> {
  final ActivityFilter _f = ActivityFilter();
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void upd(VoidCallback fn) {
            setState(fn);
            setSheet(() {});
          }

          Widget chips<T>(List<(String, T?)> options, T? current, void Function(T?) onPick) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final o in options)
                    ChoiceChip(label: Text(o.$1), selected: current == o.$2, onSelected: (_) => onPick(o.$2)),
                ],
              );

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ctx.t('filters'), style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 16),
                Text(ctx.t('difficulty'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                chips<int>([(ctx.t('any'), null), (ctx.t('easy'), 1), (ctx.t('medium'), 2), (ctx.t('deep'), 3)], _f.difficulty, (v) => upd(() => _f.difficulty = v)),
                const SizedBox(height: 16),
                Text(ctx.t('duration'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                chips<int>([(ctx.t('any'), null), ('≤ 15 ${ctx.t('min')}', 15), ('≤ 30 ${ctx.t('min')}', 30), ('≤ 60 ${ctx.t('min')}', 60)], _f.maxMinutes, (v) => upd(() => _f.maxMinutes = v)),
                const SizedBox(height: 16),
                Text(ctx.t('status'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                chips<bool>([(ctx.t('any'), null), (ctx.t('not_done'), false), (ctx.t('done'), true)], _f.completed, (v) => upd(() => _f.completed = v)),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(ctx.t('favorites_only')),
                  value: _f.favoritesOnly,
                  onChanged: (v) => upd(() => _f.favoritesOnly = v),
                ),
                Row(children: [
                  TextButton(
                    onPressed: () => upd(() {
                      _f.difficulty = null;
                      _f.maxMinutes = null;
                      _f.completed = null;
                      _f.favoritesOnly = false;
                      _f.categoryId = null;
                    }),
                    child: Text(ctx.t('clear_all')),
                  ),
                  const Spacer(),
                  FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.t('apply'))),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentController>();
    final lang = context.lang;
    final list = content.search(_f, lang);

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _f.query = v),
              decoration: InputDecoration(
                hintText: context.t('search_activities'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _f.query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _search.clear();
                          _f.query = '';
                        }),
                      ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            onPressed: _openFilters,
            icon: Badge(isLabelVisible: _f.active, smallSize: 8, child: const Icon(Icons.tune)),
          ),
        ]),
      ),
      SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text(context.t('all')), selected: _f.categoryId == null, onSelected: (_) => setState(() => _f.categoryId = null)),
            ),
            for (final c in content.categories)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  avatar: Icon(iconFor(c.icon), size: 16, color: hexColor(c.color)),
                  label: Text(c.name(lang)),
                  selected: _f.categoryId == c.id,
                  onSelected: (_) => setState(() => _f.categoryId = _f.categoryId == c.id ? null : c.id),
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: Align(alignment: Alignment.centerLeft, child: Text(context.t('n_results', {'n': '${list.length}'}), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.fade(0.6)))),
      ),
      Expanded(
        child: content.loading && content.activities.isEmpty
            ? const LoadingView()
            : list.isEmpty
                ? EmptyState(
                    icon: Icons.search_off,
                    title: context.t('no_results'),
                    message: context.t('no_results_sub'),
                    actionLabel: context.t('clear_all'),
                    onAction: () => setState(() {
                      _f.query = '';
                      _search.clear();
                      _f.difficulty = null;
                      _f.maxMinutes = null;
                      _f.completed = null;
                      _f.favoritesOnly = false;
                      _f.categoryId = null;
                    }),
                  )
                : RefreshIndicator(
                    onRefresh: content.load,
                    child: LayoutBuilder(builder: (context, box) {
                      final wide = box.maxWidth >= 720;
                      final pad = EdgeInsets.fromLTRB(wide ? 24 : 16, 4, wide ? 24 : 16, 20);
                      if (!wide) {
                        return ListView.separated(
                          padding: pad,
                          itemCount: list.length,
                          separatorBuilder: (_, __) => const _RowDivider(),
                          itemBuilder: (_, i) => ActivityTile(activity: list[i]),
                        );
                      }
                      // Tablets / desktop: 2 or 3 columns, same row design.
                      return Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1200),
                          child: GridView.builder(
                            padding: pad,
                            itemCount: list.length,
                            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 520,
                              mainAxisExtent: 148,
                              crossAxisSpacing: 28,
                              mainAxisSpacing: 0,
                            ),
                            itemBuilder: (_, i) => Column(children: [
                              Expanded(child: ActivityTile(activity: list[i])),
                              const _RowDivider(),
                            ]),
                          ),
                        ),
                      );
                    }),
                  ),
      ),
    ]);
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();
  @override
  Widget build(BuildContext context) => Divider(height: 1, thickness: 1, color: Theme.of(context).colorScheme.onSurface.fade(0.08));
}

class ActivityTile extends StatelessWidget {
  final Activity activity;
  const ActivityTile({super.key, required this.activity});

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentController>();
    final cat = content.catById[activity.categoryId];
    final lang = context.lang;
    final fav = content.isFavActivity(activity.id);
    final done = content.completedCount(activity.id) > 0;
    final color = hexColor(cat?.color ?? '#8E3B5A');
    final scheme = Theme.of(context).colorScheme;
    final other = lang == 'sw' ? 'en' : 'sw';
    // Both languages are always shown; the active language comes first.
    final bodyStyle = TextStyle(fontSize: 12.5, height: 1.3, color: scheme.onSurface.fade(0.75));
    final subStyle = TextStyle(fontSize: 12, height: 1.3, fontStyle: FontStyle.italic, color: scheme.onSurface.fade(0.55));
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ActivityDetailScreen(activityId: activity.id))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox.square(
            dimension: 88,
            child: CategoryArt(color: color, icon: iconFor(cat?.icon ?? 'favorite'), imagePath: activity.imagePath ?? cat?.imagePath, radius: 16, height: 88),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(activity.title(lang), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, height: 1.2)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Pill('${activity.minutes} ${context.t('min')}', icon: Icons.schedule, color: color),
                if (done) Pill(context.t('done'), icon: Icons.check, color: const Color(0xFF3F7C85)),
              ]),
              const SizedBox(height: 6),
              Text(activity.desc(lang), maxLines: 2, overflow: TextOverflow.ellipsis, style: bodyStyle),
              const SizedBox(height: 2),
              Text(activity.desc(other), maxLines: 2, overflow: TextOverflow.ellipsis, style: subStyle),
            ]),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: context.t('favorites'),
            icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: fav ? scheme.primary : null),
            onPressed: () async {
              try {
                await content.toggleFavActivity(activity.id);
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
          ),
        ]),
      ),
    );
  }
}
