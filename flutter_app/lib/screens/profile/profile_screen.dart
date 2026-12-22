import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../services/api.dart';
import '../../state/auth_controller.dart';
import '../../state/couple_controller.dart';
import '../admin/admin_home_screen.dart';
import '../couple/couple_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final couple = context.watch<CoupleController>();
    return Scaffold(
      appBar: AppBar(title: Text(context.t('profile'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: Column(children: [
            Avatar(path: auth.profile?.avatarPath, name: auth.displayName, size: 96),
            const SizedBox(height: 12),
            Text(auth.displayName, style: Theme.of(context).textTheme.headlineSmall),
            Text(auth.user?.email ?? '', style: TextStyle(color: Theme.of(context).colorScheme.onSurface.fade(0.65))),
          ]),
        ),
        const SizedBox(height: 20),
        _Item(Icons.edit_outlined, context.t('edit_profile'), () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EditProfileScreen()))),
        _Item(Icons.favorite_outline, context.t('our_space'), () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoupleScreen())),
            trailing: Pill(switch (couple.status) {
              ConnectionStatus.connected => context.t('status_connected'),
              ConnectionStatus.waiting => context.t('status_waiting'),
              ConnectionStatus.none => context.t('status_none'),
            })),
        _Item(Icons.settings_outlined, context.t('settings'), () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
        if (auth.isAdmin) _Item(Icons.admin_panel_settings_outlined, context.t('admin_panel'), () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminHomeScreen()))),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
          icon: const Icon(Icons.logout),
          label: Text(context.t('log_out')),
          onPressed: () async {
            final ok = await confirm(context, title: context.t('log_out'), message: context.t('log_out_msg'), confirmLabel: context.t('log_out'));
            if (!ok) return;
            await auth.signOut();
            if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
          },
        ),
      ]),
    );
  }
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;
  const _Item(this.icon, this.label, this.onTap, {this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          onTap: onTap,
          child: Row(children: [
            Icon(icon),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            if (trailing != null) trailing!,
            const Icon(Icons.chevron_right),
          ]),
        ),
      );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: context.read<AuthController>().profile?.displayName ?? '');
  late final _bio = TextEditingController(text: context.read<AuthController>().profile?.bio ?? '');
  late DateTime? _birthday = context.read<AuthController>().profile?.birthday;
  late DateTime? _anniv = context.read<AuthController>().profile?.anniversary;
  late String? _status = context.read<AuthController>().profile?.relationshipStatus;
  Uint8List? _avatar;
  bool _busy = false;

  static const _statuses = ['dating', 'engaged', 'married', 'long_distance', 'other'];

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, maxHeight: 600, imageQuality: 85);
      if (x == null) return;
      final b = await x.readAsBytes();
      setState(() => _avatar = b);
    } catch (_) {
      if (mounted) showSnack(context, context.t('err_generic'), error: true);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final api = context.read<Api>();
    final auth = context.read<AuthController>();
    setState(() => _busy = true);
    try {
      String? newPath;
      final oldPath = auth.profile?.avatarPath;
      if (_avatar != null) newPath = await api.uploadAvatar(_avatar!);
      await api.updateProfile({
        'display_name': _name.text.trim(),
        'bio': _bio.text.trim().isEmpty ? null : _bio.text.trim(),
        'birthday': _birthday == null ? null : fmtDay(_birthday!),
        'anniversary': _anniv == null ? null : fmtDay(_anniv!),
        'relationship_status': _status,
        if (newPath != null) 'avatar_path': newPath,
      });
      if (newPath != null && oldPath != null) await api.removeFile('avatars', oldPath);
      await auth.refreshProfile();
      if (!mounted) return;
      await context.read<CoupleController>().load(silent: true);
      if (!mounted) return;
      showSnack(context, context.t('profile_saved'));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDate(bool birthday) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: (birthday ? _birthday : _anniv) ?? DateTime(now.year - (birthday ? 25 : 0), now.month, now.day),
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (d != null) setState(() => birthday ? _birthday = d : _anniv = d);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    return Scaffold(
      appBar: AppBar(title: Text(context.t('edit_profile'))),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Center(
            child: Stack(children: [
              _avatar != null
                  ? ClipOval(child: Image.memory(_avatar!, width: 104, height: 104, fit: BoxFit.cover))
                  : Avatar(path: auth.profile?.avatarPath, name: _name.text, size: 104),
              Positioned(
                right: 0,
                bottom: 0,
                child: CircleAvatar(radius: 18, backgroundColor: AppColors.wine, child: IconButton(padding: EdgeInsets.zero, icon: const Icon(Icons.camera_alt, color: Colors.white, size: 18), onPressed: _pickAvatar)),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          AppTextField(controller: _name, label: context.t('your_name'), icon: Icons.person_outline, validator: validateRequired, maxLength: 60),
          const SizedBox(height: 6),
          AppTextField(controller: _bio, label: context.t('bio'), icon: Icons.notes, maxLines: 3, maxLength: 280),
          const SizedBox(height: 6),
          AppCard(
            onTap: () => _pickDate(true),
            child: Row(children: [const Icon(Icons.cake_outlined), const SizedBox(width: 12), Expanded(child: Text(_birthday == null ? context.t('birthday') : '${context.t('birthday')}: ${fmtDate(_birthday!, context.lang)}')), const Icon(Icons.edit_calendar)]),
          ),
          const SizedBox(height: 12),
          AppCard(
            onTap: () => _pickDate(false),
            child: Row(children: [const Icon(Icons.favorite_border), const SizedBox(width: 12), Expanded(child: Text(_anniv == null ? context.t('anniversary') : '${context.t('anniversary')}: ${fmtDate(_anniv!, context.lang)}')), const Icon(Icons.edit_calendar)]),
          ),
          const SizedBox(height: 16),
          Text(context.t('relationship_status'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in _statuses) ChoiceChip(label: Text(context.t('rel_$s')), selected: _status == s, onSelected: (v) => setState(() => _status = v ? s : null)),
          ]),
          const SizedBox(height: 24),
          PrimaryButton(label: context.t('save'), loading: _busy, onPressed: _save),
        ]),
      ),
    );
  }
}
