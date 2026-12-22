import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'dart:typed_data';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../state/auth_controller.dart';
import '../../state/couple_controller.dart';
import '../../state/other_controllers.dart';
import '../couple/couple_screen.dart';

class MemoriesScreen extends StatefulWidget {
  const MemoriesScreen({super.key});
  @override
  State<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends State<MemoriesScreen> {
  bool _favOnly = false;

  @override
  Widget build(BuildContext context) {
    final couple = context.watch<CoupleController>();
    final mem = context.watch<MemoriesController>();
    final lang = context.lang;

    if (!couple.hasSpace) {
      return EmptyState(
        icon: Icons.photo_album_outlined,
        title: context.t('memories_need_space'),
        message: context.t('memories_need_space_sub'),
        actionLabel: context.t('open_couple'),
        onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoupleScreen())),
      );
    }

    final items = mem.items.where((m) => !_favOnly || m.isFavorite).toList();
    final groups = <String, List<Memory>>{};
    for (final m in items) {
      groups.putIfAbsent(fmtMonth(m.date, lang), () => []).add(m);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const MemoryEditScreen()));
        },
        icon: const Icon(Icons.add_a_photo),
        label: Text(context.t('add_memory')),
      ),
      body: mem.loading && mem.items.isEmpty
          ? const LoadingView()
          : mem.error != null && mem.items.isEmpty
              ? ErrorView(error: mem.error!, onRetry: mem.load)
              : RefreshIndicator(
                  onRefresh: mem.load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: [
                    Row(children: [
                      FilterChip(label: Text(context.t('favorites')), avatar: const Icon(Icons.favorite, size: 16), selected: _favOnly, onSelected: (v) => setState(() => _favOnly = v)),
                      const Spacer(),
                      Text(context.t('n_memories', {'n': '${mem.items.length}'}), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.fade(0.6))),
                    ]),
                    if (items.isEmpty)
                      SizedBox(
                        height: 380,
                        child: EmptyState(
                          icon: Icons.favorite_border,
                          title: _favOnly ? context.t('no_fav_memories') : context.t('no_memories'),
                          message: _favOnly ? null : context.t('no_memories_sub'),
                        ),
                      ),
                    for (final entry in groups.entries) ...[
                      SectionTitle(entry.key),
                      for (final m in entry.value) _MemoryCard(memory: m),
                    ],
                  ]),
                ),
    );
  }
}

class _MemoryCard extends StatelessWidget {
  final Memory memory;
  const _MemoryCard({required this.memory});

  @override
  Widget build(BuildContext context) {
    final mem = context.read<MemoriesController>();
    final lang = context.lang;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MemoryDetailScreen(memoryId: memory.id))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (memory.mediaPath != null)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
              child: SignedImage(bucket: 'memories', path: memory.mediaPath!, height: 210, width: double.infinity),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(fmtDate(memory.date, lang), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
                  const SizedBox(height: 2),
                  Text(memory.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  if ((memory.caption ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(memory.caption!, maxLines: 3, overflow: TextOverflow.ellipsis),
                  ],
                ]),
              ),
              IconButton(
                icon: Icon(memory.isFavorite ? Icons.favorite : Icons.favorite_border, color: memory.isFavorite ? Theme.of(context).colorScheme.primary : null),
                onPressed: () async {
                  try {
                    await mem.toggleFavorite(memory);
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class MemoryDetailScreen extends StatelessWidget {
  final String memoryId;
  const MemoryDetailScreen({super.key, required this.memoryId});

  @override
  Widget build(BuildContext context) {
    final mem = context.watch<MemoriesController>();
    final auth = context.read<AuthController>();
    final couple = context.watch<CoupleController>();
    Memory? m;
    for (final x in mem.items) {
      if (x.id == memoryId) m = x;
    }
    if (m == null) return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.search_off, title: context.t('not_found')));
    final memory = m;
    final mine = memory.createdBy == auth.userId;
    String author = '';
    for (final x in couple.members) {
      if (x.profile.id == memory.createdBy) author = x.profile.displayName;
    }
    return Scaffold(
      appBar: AppBar(actions: [
        IconButton(
          icon: Icon(memory.isFavorite ? Icons.favorite : Icons.favorite_border),
          onPressed: () async {
            try {
              await mem.toggleFavorite(memory);
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          },
        ),
        IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MemoryEditScreen(existing: memory)))),
        if (mine)
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(context, title: context.t('delete_memory'), message: context.t('delete_memory_msg'), confirmLabel: context.t('delete'), danger: true);
              if (!ok) return;
              try {
                await mem.remove(memory);
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
          ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (memory.mediaPath != null)
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  backgroundColor: Colors.black,
                  appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
                  body: Center(child: InteractiveViewer(child: SignedImage(bucket: 'memories', path: memory.mediaPath!, fit: BoxFit.contain))),
                ),
              ),
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(22), child: SignedImage(bucket: 'memories', path: memory.mediaPath!, height: 320, width: double.infinity)),
          ),
        const SizedBox(height: 16),
        Text(fmtDate(memory.date, context.lang), style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
        const SizedBox(height: 4),
        Text(memory.title, style: Theme.of(context).textTheme.headlineMedium),
        if ((memory.caption ?? '').isNotEmpty) ...[const SizedBox(height: 12), Text(memory.caption!, style: const TextStyle(fontSize: 16, height: 1.5))],
        if (author.isNotEmpty) ...[const SizedBox(height: 16), Text(context.t('added_by', {'name': author}), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.fade(0.6)))],
      ]),
    );
  }
}

class MemoryEditScreen extends StatefulWidget {
  final Memory? existing;
  const MemoryEditScreen({super.key, this.existing});
  @override
  State<MemoryEditScreen> createState() => _MemoryEditScreenState();
}

class _MemoryEditScreenState extends State<MemoryEditScreen> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _caption = TextEditingController(text: widget.existing?.caption ?? '');
  late DateTime _date = widget.existing?.date ?? DateTime.now();
  Uint8List? _image;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource src) async {
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (bytes.length > 9 * 1024 * 1024) {
        if (mounted) showSnack(context, context.t('image_too_big'), error: true);
        return;
      }
      setState(() => _image = bytes);
    } catch (_) {
      if (mounted) showSnack(context, context.t('err_generic'), error: true);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final mem = context.read<MemoriesController>();
    final coupleId = context.read<CoupleController>().coupleId;
    if (coupleId == null) return;
    setState(() => _busy = true);
    try {
      if (widget.existing == null) {
        await mem.add(coupleId: coupleId, title: _title.text.trim(), caption: _caption.text.trim().isEmpty ? null : _caption.text.trim(), date: _date, image: _image);
      } else {
        await mem.edit(widget.existing!, title: _title.text.trim(), caption: _caption.text.trim().isEmpty ? null : _caption.text.trim(), date: _date);
      }
      if (!mounted) return;
      context.read<ProgressController>().load();
      showSnack(context, context.t('memory_saved'));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? context.t('edit_memory') : context.t('add_memory'))),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (!editing) ...[
            GestureDetector(
              onTap: () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (ctx) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    ListTile(leading: const Icon(Icons.photo_library), title: Text(ctx.t('from_gallery')), onTap: () { Navigator.pop(ctx); _pick(ImageSource.gallery); }),
                    ListTile(leading: const Icon(Icons.photo_camera), title: Text(ctx.t('from_camera')), onTap: () { Navigator.pop(ctx); _pick(ImageSource.camera); }),
                  ]),
                ),
              ),
              child: Container(
                height: 220,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.fade(0.08),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Theme.of(context).colorScheme.primary.fade(0.3)),
                  image: _image == null ? null : DecorationImage(image: MemoryImage(_image!), fit: BoxFit.cover),
                ),
                child: _image == null
                    ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.add_a_photo, size: 40, color: AppColors.wine),
                        const SizedBox(height: 8),
                        Text(context.t('add_photo')),
                      ])
                    : null,
              ),
            ),
            const SizedBox(height: 16),
          ],
          AppTextField(controller: _title, label: context.t('title'), icon: Icons.title, validator: validateRequired, maxLength: 120),
          const SizedBox(height: 6),
          AppTextField(controller: _caption, label: context.t('caption'), icon: Icons.notes, maxLines: 4, maxLength: 2000),
          const SizedBox(height: 6),
          AppCard(
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(1950), lastDate: DateTime.now().add(const Duration(days: 365)));
              if (d != null) setState(() => _date = d);
            },
            child: Row(children: [const Icon(Icons.event), const SizedBox(width: 12), Expanded(child: Text(fmtDate(_date, context.lang))), const Icon(Icons.edit_calendar)]),
          ),
          const SizedBox(height: 22),
          PrimaryButton(label: context.t('save'), loading: _busy, onPressed: _save),
        ]),
      ),
    );
  }
}
