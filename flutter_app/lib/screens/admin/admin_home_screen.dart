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
import 'admin_content_screens.dart';

/// Every action here is also enforced by Row Level Security (is_admin()), so
/// hiding the UI is a convenience, not the security boundary.
class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    if (!context.watch<AuthController>().isAdmin) {
      return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.lock, title: context.t('err_not_allowed')));
    }
    Widget tile(IconData icon, String label, Widget page, Color color) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
            child: Row(children: [
              CircleAvatar(backgroundColor: color.fade(0.15), child: Icon(icon, color: color)),
              const SizedBox(width: 14),
              Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              const Icon(Icons.chevron_right),
            ]),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(context.t('admin_panel'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        tile(Icons.insights, context.t('admin_stats'), const AdminStatsScreen(), AppColors.teal),
        tile(Icons.list_alt, context.t('admin_activities'), const AdminActivitiesScreen(), AppColors.wine),
        tile(Icons.category, context.t('admin_categories'), const AdminCategoriesScreen(), const Color(0xFF5B4B8A)),
        tile(Icons.flag, context.t('admin_reports'), const AdminReportsScreen(), const Color(0xFFB9553A)),
      ]),
    );
  }
}

class AdminStatsScreen extends StatefulWidget {
  const AdminStatsScreen({super.key});
  @override
  State<AdminStatsScreen> createState() => _AdminStatsScreenState();
}

class _AdminStatsScreenState extends State<AdminStatsScreen> {
  Map<String, dynamic>? _s;
  Object? _err;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      _s = await context.read<Api>().adminStats();
    } catch (e) {
      _err = e;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    Widget stat(String key, IconData icon, Color color) => AppCard(
          child: Row(children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${s?[key] ?? 0}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                Text(context.t('as_$key'), style: const TextStyle(fontSize: 11.5), maxLines: 2),
              ]),
            ),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: Text(context.t('admin_stats'))),
      body: _loading
          ? const LoadingView()
          : _err != null
              ? ErrorView(error: _err!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.9,
                      children: [
                        stat('users', Icons.people, AppColors.wine),
                        stat('new_users_7d', Icons.person_add, AppColors.teal),
                        stat('active_couples', Icons.favorite, const Color(0xFFB03A5B)),
                        stat('activities', Icons.list_alt, const Color(0xFF5B4B8A)),
                        stat('completions', Icons.check_circle, AppColors.teal),
                        stat('completions_7d', Icons.trending_up, const Color(0xFFD1802F)),
                        stat('memories', Icons.photo_album, const Color(0xFF8C6D46)),
                        stat('game_sessions', Icons.sports_esports, const Color(0xFF2F6F5E)),
                        stat('open_reports', Icons.flag, const Color(0xFFB9553A)),
                      ],
                    ),
                    SectionTitle(context.t('as_top_activities')),
                    for (final t in (s?['top_activities'] as List? ?? []))
                      ListTile(contentPadding: EdgeInsets.zero, title: Text('${(t as Map)['title']}'), trailing: Text('${t['n']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                  ]),
                ),
    );
  }
}

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});
  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  List<ReportRow> _rows = [];
  bool _openOnly = true;
  bool _loading = true;
  Object? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      _rows = await context.read<Api>().adminReports(openOnly: _openOnly);
    } catch (e) {
      _err = e;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _act(Future<void> Function() f) async {
    try {
      await f();
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<Api>();
    return Scaffold(
      appBar: AppBar(title: Text(context.t('admin_reports')), actions: [
        FilterChip(
          label: Text(context.t('open_only')),
          selected: _openOnly,
          onSelected: (v) {
            _openOnly = v;
            _load();
          },
        ),
        const SizedBox(width: 12),
      ]),
      body: _loading
          ? const LoadingView()
          : _err != null
              ? ErrorView(error: _err!, onRetry: _load)
              : _rows.isEmpty
                  ? EmptyState(icon: Icons.verified, title: context.t('no_reports'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final r = _rows[i];
                        return AppCard(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Pill(context.t('reason_${r.reason}'), icon: Icons.flag, color: const Color(0xFFB9553A)),
                              const SizedBox(width: 8),
                              Pill(r.status, color: r.status == 'open' ? AppColors.gold : AppColors.teal),
                              const Spacer(),
                              Text(fmtDate(r.createdAt.toLocal(), context.lang), style: const TextStyle(fontSize: 11.5)),
                            ]),
                            const SizedBox(height: 8),
                            Text(r.targetLabel ?? '-', style: const TextStyle(fontWeight: FontWeight.w800)),
                            if ((r.details ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(r.details!)),
                            const SizedBox(height: 8),
                            Wrap(spacing: 8, children: [
                              if (r.activityId != null)
                                TextButton.icon(
                                  icon: const Icon(Icons.edit, size: 18),
                                  label: Text(context.t('edit')),
                                  onPressed: () {
                                    final a = context.read<ContentController>().actById[r.activityId];
                                    if (a != null) Navigator.push(context, MaterialPageRoute(builder: (_) => AdminActivityEditor(activity: a)));
                                  },
                                ),
                              if (r.activityId != null)
                                TextButton.icon(
                                  icon: const Icon(Icons.visibility_off, size: 18),
                                  label: Text(context.t('hide_content')),
                                  onPressed: () => _act(() async {
                                    await api.adminSetActivityActive(r.activityId!, false);
                                    await api.adminResolveReport(r.id, 'resolved');
                                    if (mounted) await context.read<ContentController>().load();
                                  }),
                                ),
                              if (r.status == 'open') ...[
                                TextButton.icon(icon: const Icon(Icons.check, size: 18), label: Text(context.t('resolve')), onPressed: () => _act(() => api.adminResolveReport(r.id, 'resolved'))),
                                TextButton.icon(icon: const Icon(Icons.close, size: 18), label: Text(context.t('dismiss')), onPressed: () => _act(() => api.adminResolveReport(r.id, 'dismissed'))),
                              ],
                              TextButton.icon(icon: const Icon(Icons.delete_outline, size: 18), label: Text(context.t('delete')), onPressed: () => _act(() => api.adminDeleteReport(r.id))),
                            ]),
                          ]),
                        );
                      },
                    ),
    );
  }
}
