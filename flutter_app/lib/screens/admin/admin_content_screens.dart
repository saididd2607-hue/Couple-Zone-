import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/api.dart';
import '../../state/content_controller.dart';

Future<String?> _pickIllustration(BuildContext context, Api api, {bool activity = false}) async {
  // Activity photos are stored small (<= 1 MB bucket limit) for fast loading.
  final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: activity ? 900 : 1600, maxHeight: activity ? 900 : 1600, imageQuality: activity ? 80 : 85);
  if (x == null) return null;
  final Uint8List bytes = await x.readAsBytes();
  var ext = x.name.contains('.') ? x.name.split('.').last.toLowerCase() : 'jpg';
  if (!const ['jpg', 'jpeg', 'png', 'webp'].contains(ext)) ext = 'jpg';
  return api.adminUploadIllustration(bytes, ext, activity: activity);
}

// ------------------------------------------------------------- activities
class AdminActivitiesScreen extends StatefulWidget {
  const AdminActivitiesScreen({super.key});
  @override
  State<AdminActivitiesScreen> createState() => _AdminActivitiesScreenState();
}

class _AdminActivitiesScreenState extends State<AdminActivitiesScreen> {
  final _q = TextEditingController();
  String? _cat;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cc = context.watch<ContentController>();
    final lang = context.lang;
    final q = _q.text.trim().toLowerCase();
    final list = cc.activities.where((a) {
      if (_cat != null && a.categoryId != _cat) return false;
      if (q.isEmpty) return true;
      return a.titleEn.toLowerCase().contains(q) || a.titleSw.toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) => a.titleEn.compareTo(b.titleEn));
    return Scaffold(
      appBar: AppBar(title: Text(context.t('admin_activities'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminActivityEditor())),
        icon: const Icon(Icons.add),
        label: Text(context.t('add')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.t('search')),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            Padding(
              padding: const EdgeInsets.all(4),
              child: ChoiceChip(label: Text(context.t('all')), selected: _cat == null, onSelected: (_) => setState(() => _cat = null)),
            ),
            for (final c in cc.categories)
              Padding(
                padding: const EdgeInsets.all(4),
                child: ChoiceChip(label: Text(c.name(lang)), selected: _cat == c.id, onSelected: (_) => setState(() => _cat = c.id)),
              ),
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? EmptyState(icon: Icons.search_off, title: context.t('no_results'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final a = list[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AdminActivityEditor(activity: a))),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(a.title(lang), style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text(cc.catById[a.categoryId]?.name(lang) ?? '', style: const TextStyle(fontSize: 12)),
                            ]),
                          ),
                          if (!a.isActive) Pill(context.t('hidden'), color: AppColors.gold),
                          const Icon(Icons.chevron_right),
                        ]),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

class AdminActivityEditor extends StatefulWidget {
  final Activity? activity;
  const AdminActivityEditor({super.key, this.activity});
  @override
  State<AdminActivityEditor> createState() => _AdminActivityEditorState();
}

class _AdminActivityEditorState extends State<AdminActivityEditor> {
  final _form = GlobalKey<FormState>();
  late final _titleEn = TextEditingController(text: widget.activity?.titleEn);
  late final _titleSw = TextEditingController(text: widget.activity?.titleSw);
  late final _descEn = TextEditingController(text: widget.activity?.descEn);
  late final _descSw = TextEditingController(text: widget.activity?.descSw);
  late final _instrEn = TextEditingController(text: widget.activity?.instrEn);
  late final _instrSw = TextEditingController(text: widget.activity?.instrSw);
  late final _minutes = TextEditingController(text: '${widget.activity?.minutes ?? 15}');
  late String? _categoryId = widget.activity?.categoryId;
  late int _difficulty = widget.activity?.difficulty ?? 1;
  late bool _active = widget.activity?.isActive ?? true;
  late String? _image = widget.activity?.imagePath;
  bool _saving = false;
  bool _uploading = false;

  @override
  void dispose() {
    for (final c in [_titleEn, _titleSw, _descEn, _descSw, _instrEn, _instrSw, _minutes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _upload() async {
    setState(() => _uploading = true);
    try {
      final p = await _pickIllustration(context, context.read<Api>(), activity: true);
      if (p != null) setState(() => _image = p);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_categoryId == null) {
      showSnack(context, context.t('v_required'));
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<Api>().adminSaveActivity({
        'category_id': _categoryId,
        'title_en': _titleEn.text.trim(),
        'title_sw': _titleSw.text.trim(),
        'description_en': _descEn.text.trim(),
        'description_sw': _descSw.text.trim(),
        'instructions_en': _instrEn.text.trim(),
        'instructions_sw': _instrSw.text.trim(),
        'duration_minutes': int.parse(_minutes.text.trim()),
        'difficulty': _difficulty,
        'is_active': _active,
        'image_path': _image,
      }, id: widget.activity?.id);
      if (!mounted) return;
      await context.read<ContentController>().load(force: true);
      if (!mounted) return;
      showSnack(context, context.t('saved'));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showError(context, e);
      }
    }
  }

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? context.t('v_required') : null;

  @override
  Widget build(BuildContext context) {
    final cc = context.watch<ContentController>();
    final lang = context.lang;
    final cat = _categoryId == null ? null : cc.catById[_categoryId];
    return Scaffold(
      appBar: AppBar(title: Text(context.t(widget.activity == null ? 'add_activity' : 'edit_activity'))),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          CategoryArt(
            color: hexColor(cat?.color ?? '#8E3B5A'),
            icon: iconFor(cat?.icon ?? 'favorite'),
            imagePath: _image,
            height: 150,
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _uploading ? null : _upload,
                icon: _uploading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.image),
                label: Text(context.t('upload_illustration')),
              ),
            ),
            if (_image != null) IconButton(tooltip: context.t('remove'), onPressed: () => setState(() => _image = null), icon: const Icon(Icons.delete_outline)),
          ]),
          const SizedBox(height: 14),
          Text(context.t('category'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final c in cc.categories) ChoiceChip(label: Text(c.name(lang)), selected: _categoryId == c.id, onSelected: (_) => setState(() => _categoryId = c.id)),
          ]),
          const SizedBox(height: 14),
          AppTextField(controller: _titleEn, label: '${context.t('title')} (EN)', validator: _req, maxLength: 160),
          const SizedBox(height: 10),
          AppTextField(controller: _titleSw, label: '${context.t('title')} (SW)', validator: _req, maxLength: 160),
          const SizedBox(height: 10),
          AppTextField(controller: _descEn, label: '${context.t('description')} (EN)', validator: _req, maxLines: 3),
          const SizedBox(height: 10),
          AppTextField(controller: _descSw, label: '${context.t('description')} (SW)', validator: _req, maxLines: 3),
          const SizedBox(height: 10),
          AppTextField(controller: _instrEn, label: '${context.t('instructions')} (EN)', maxLines: 4),
          const SizedBox(height: 10),
          AppTextField(controller: _instrSw, label: '${context.t('instructions')} (SW)', maxLines: 4),
          const SizedBox(height: 10),
          AppTextField(
            controller: _minutes,
            label: context.t('minutes'),
            keyboard: TextInputType.number,
            validator: (v) {
              final n = int.tryParse((v ?? '').trim());
              return (n == null || n < 1 || n > 1440) ? context.t('v_required') : null;
            },
          ),
          const SizedBox(height: 14),
          Text(context.t('difficulty'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 1, label: Text(context.t('diff_1'))),
              ButtonSegment(value: 2, label: Text(context.t('diff_2'))),
              ButtonSegment(value: 3, label: Text(context.t('diff_3'))),
            ],
            selected: {_difficulty},
            onSelectionChanged: (s) => setState(() => _difficulty = s.first),
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(context.t('active')), value: _active, onChanged: (v) => setState(() => _active = v)),
          const SizedBox(height: 10),
          PrimaryButton(label: context.t('save'), loading: _saving, onPressed: _save, icon: Icons.check),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------- categories
class AdminCategoriesScreen extends StatelessWidget {
  const AdminCategoriesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final cc = context.watch<ContentController>();
    final lang = context.lang;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('admin_categories'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminCategoryEditor())),
        icon: const Icon(Icons.add),
        label: Text(context.t('add')),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        for (final c in cc.categories)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AdminCategoryEditor(category: c))),
              child: Row(children: [
                CircleAvatar(backgroundColor: hexColor(c.color).fade(0.18), child: Icon(iconFor(c.icon), color: hexColor(c.color))),
                const SizedBox(width: 12),
                Expanded(child: Text(c.name(lang), style: const TextStyle(fontWeight: FontWeight.w800))),
                if (!c.isActive) Pill(context.t('hidden'), color: AppColors.gold),
                const Icon(Icons.chevron_right),
              ]),
            ),
          ),
      ]),
    );
  }
}

class AdminCategoryEditor extends StatefulWidget {
  final Category? category;
  const AdminCategoryEditor({super.key, this.category});
  @override
  State<AdminCategoryEditor> createState() => _AdminCategoryEditorState();
}

class _AdminCategoryEditorState extends State<AdminCategoryEditor> {
  final _form = GlobalKey<FormState>();
  late final _slug = TextEditingController(text: widget.category?.slug);
  late final _nameEn = TextEditingController(text: widget.category?.nameEn);
  late final _nameSw = TextEditingController(text: widget.category?.nameSw);
  late final _color = TextEditingController(text: widget.category?.color ?? '#8E3B5A');
  late final _sort = TextEditingController(text: '${widget.category?.sortOrder ?? 100}');
  late String _icon = widget.category?.icon ?? 'favorite';
  late bool _active = widget.category?.isActive ?? true;
  late String? _image = widget.category?.imagePath;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_slug, _nameEn, _nameSw, _color, _sort]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _upload() async {
    try {
      final p = await _pickIllustration(context, context.read<Api>());
      if (p != null) setState(() => _image = p);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.read<Api>().adminSaveCategory({
        'slug': _slug.text.trim(),
        'name_en': _nameEn.text.trim(),
        'name_sw': _nameSw.text.trim(),
        'color': _color.text.trim(),
        'icon': _icon,
        'sort_order': int.parse(_sort.text.trim()),
        'is_active': _active,
        'image_path': _image,
      }, id: widget.category?.id);
      if (!mounted) return;
      await context.read<ContentController>().load(force: true);
      if (!mounted) return;
      showSnack(context, context.t('saved'));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showError(context, e);
      }
    }
  }

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? context.t('v_required') : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t(widget.category == null ? 'add_category' : 'edit_category'))),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          CategoryArt(color: hexColor(_color.text), icon: iconFor(_icon), imagePath: _image, height: 130),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _upload, icon: const Icon(Icons.image), label: Text(context.t('upload_illustration')))),
            if (_image != null) IconButton(tooltip: context.t('remove'), onPressed: () => setState(() => _image = null), icon: const Icon(Icons.delete_outline)),
          ]),
          const SizedBox(height: 14),
          AppTextField(
            controller: _slug,
            label: 'Slug',
            enabled: widget.category == null,
            validator: (v) => RegExp(r'^[a-z0-9_]+$').hasMatch((v ?? '').trim()) ? null : context.t('v_slug'),
          ),
          const SizedBox(height: 10),
          AppTextField(controller: _nameEn, label: '${context.t('title')} (EN)', validator: _req),
          const SizedBox(height: 10),
          AppTextField(controller: _nameSw, label: '${context.t('title')} (SW)', validator: _req),
          const SizedBox(height: 10),
          AppTextField(
            controller: _color,
            label: context.t('color_hex'),
            validator: (v) => RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch((v ?? '').trim()) ? null : context.t('v_color'),
            action: TextInputAction.done,
            onSubmitted: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          AppTextField(
            controller: _sort,
            label: context.t('sort_order'),
            keyboard: TextInputType.number,
            validator: (v) => int.tryParse((v ?? '').trim()) == null ? context.t('v_required') : null,
          ),
          const SizedBox(height: 14),
          Text(context.t('icon'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in kIcons.entries)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _icon = e.key),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _icon == e.key ? Theme.of(context).colorScheme.primary : Colors.transparent, width: 2),
                  ),
                  child: Icon(e.value),
                ),
              ),
          ]),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(context.t('active')), value: _active, onChanged: (v) => setState(() => _active = v)),
          const SizedBox(height: 10),
          PrimaryButton(label: context.t('save'), loading: _saving, onPressed: _save, icon: Icons.check),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}
