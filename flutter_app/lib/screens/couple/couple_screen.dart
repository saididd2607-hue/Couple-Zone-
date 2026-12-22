import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../state/auth_controller.dart';
import '../../state/couple_controller.dart';
import '../../state/other_controllers.dart';

class CoupleScreen extends StatelessWidget {
  const CoupleScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final couple = context.watch<CoupleController>();
    return Scaffold(
      appBar: AppBar(title: Text(context.t('our_space'))),
      body: couple.loading && couple.couple == null
          ? const LoadingView()
          : couple.error != null && couple.couple == null
              ? ErrorView(error: couple.error!, onRetry: couple.load)
              : RefreshIndicator(
                  onRefresh: couple.load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    _StatusCard(couple: couple),
                    const SizedBox(height: 16),
                    if (couple.status == ConnectionStatus.none) ...[
                      const _CreateCard(),
                      const SizedBox(height: 16),
                      const _JoinCard(),
                    ] else if (couple.status == ConnectionStatus.waiting)
                      const _InviteCard()
                    else
                      const _ConnectedCard(),
                  ]),
                ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final CoupleController couple;
  const _StatusCard({required this.couple});
  @override
  Widget build(BuildContext context) {
    final (icon, color, title, sub) = switch (couple.status) {
      ConnectionStatus.connected => (Icons.favorite, AppColors.teal, context.t('status_connected'), context.t('connected_with', {'name': couple.partner?.profile.displayName ?? ''})),
      ConnectionStatus.waiting => (Icons.hourglass_top, AppColors.gold, context.t('status_waiting'), context.t('waiting_partner_sub')),
      ConnectionStatus.none => (Icons.link_off, AppColors.roseGold, context.t('status_none'), context.t('connect_partner_sub')),
    };
    return AppCard(
      child: Row(children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color.fade(0.18)),
          child: Icon(icon, color: color),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            const SizedBox(height: 2),
            Text(sub, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.fade(0.7))),
          ]),
        ),
      ]),
    );
  }
}

class _CreateCard extends StatefulWidget {
  const _CreateCard();
  @override
  State<_CreateCard> createState() => _CreateCardState();
}

class _CreateCardState extends State<_CreateCard> {
  final _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    try {
      final couple = context.read<CoupleController>();
      await couple.createSpace(_name.text.trim());
      await couple.newInvite();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('create_space'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(context.t('create_space_sub')),
        const SizedBox(height: 14),
        AppTextField(controller: _name, label: context.t('space_name_optional'), icon: Icons.favorite_border, maxLength: 60),
        const SizedBox(height: 6),
        PrimaryButton(label: context.t('create_and_invite'), loading: _busy, onPressed: _create, icon: Icons.person_add_alt_1),
      ]),
    );
  }
}

class _JoinCard extends StatefulWidget {
  const _JoinCard();
  @override
  State<_JoinCard> createState() => _JoinCardState();
}

class _JoinCardState extends State<_JoinCard> {
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length != 8) {
      showSnack(context, context.t('code_8'), error: true);
      return;
    }
    setState(() => _busy = true);
    final couple = context.read<CoupleController>();
    try {
      final info = await couple.preview(code);
      if (!mounted) return;
      final accept = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.mail_outline, size: 44, color: AppColors.wine),
            const SizedBox(height: 12),
            Text(ctx.t('invitation_from', {'name': '${info['inviter_name']}'}), textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(ctx.t('invitation_sub'), textAlign: TextAlign.center),
            const SizedBox(height: 20),
            PrimaryButton(label: ctx.t('accept'), onPressed: () => Navigator.pop(ctx, true), icon: Icons.favorite),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.t('reject')),
            ),
          ]),
        ),
      );
      if (accept == null) return;
      final joined = await couple.respond(code, accept);
      if (!mounted) return;
      _code.clear();
      if (joined) {
        context.read<ProgressController>().load();
        context.read<MemoriesController>().load();
        showSnack(context, context.t('joined_success'));
      } else {
        showSnack(context, context.t('invite_rejected_msg'));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('have_code'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(context.t('have_code_sub')),
        const SizedBox(height: 14),
        TextField(
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          maxLength: 8,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')), UpperCaseFormatter()],
          style: const TextStyle(fontSize: 22, letterSpacing: 6, fontWeight: FontWeight.w800),
          textAlign: TextAlign.center,
          decoration: InputDecoration(hintText: 'XXXXXXXX', counterText: '', labelText: context.t('invitation_code')),
        ),
        const SizedBox(height: 12),
        PrimaryButton(label: context.t('continue_label'), loading: _busy, onPressed: _lookup),
      ]),
    );
  }
}

class UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

class _InviteCard extends StatefulWidget {
  const _InviteCard();
  @override
  State<_InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends State<_InviteCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final couple = context.watch<CoupleController>();
    final auth = context.read<AuthController>();
    final inv = couple.invite;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.t('your_code'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(context.t('share_code_sub')),
          const SizedBox(height: 16),
          if (inv == null)
            PrimaryButton(label: context.t('generate_code'), loading: _busy, onPressed: () => _run(() async {
                  await couple.newInvite();
                }))
          else ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18),
              decoration: BoxDecoration(color: AppColors.wine.fade(0.1), borderRadius: BorderRadius.circular(18)),
              child: SelectableText(inv.code, textAlign: TextAlign.center, style: const TextStyle(fontSize: 32, letterSpacing: 8, fontWeight: FontWeight.w900, color: AppColors.wine)),
            ),
            const SizedBox(height: 6),
            Text(context.t('code_expires', {'date': fmtDate(inv.expiresAt.toLocal(), context.lang)}), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.fade(0.6))),
            const SizedBox(height: 14),
            PrimaryButton(
              icon: Icons.share,
              label: context.t('share_invite'),
              onPressed: () => Share.share(context.t('share_text', {'name': auth.displayName, 'code': inv.code})),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.copy, size: 18),
                  label: Text(context.t('copy')),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: inv.code));
                    if (context.mounted) showSnack(context, context.t('copied'));
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(context.t('new_code')),
                  onPressed: _busy ? null : () => _run(() async {
                        await couple.newInvite();
                      }),
                ),
              ),
            ]),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      TextButton.icon(
        icon: Icon(Icons.close, color: Theme.of(context).colorScheme.error),
        label: Text(context.t('cancel_space'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        onPressed: () async {
          final ok = await confirm(context, title: context.t('cancel_space'), message: context.t('cancel_space_msg'), danger: true);
          if (ok) await _run(couple.leave);
        },
      ),
    ]);
  }
}

class _ConnectedCard extends StatelessWidget {
  const _ConnectedCard();
  @override
  Widget build(BuildContext context) {
    final couple = context.watch<CoupleController>();
    final c = couple.couple!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < couple.members.length; i++) ...[
              if (i > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Icon(Icons.favorite, color: AppColors.wine)),
              Column(children: [
                Avatar(path: couple.members[i].profile.avatarPath, name: couple.members[i].profile.displayName, size: 70),
                const SizedBox(height: 8),
                Text(couple.members[i].profile.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ],
          ]),
          const SizedBox(height: 16),
          if (c.name.isNotEmpty) Text(c.name, style: Theme.of(context).textTheme.titleLarge),
          Text(context.t('together_since', {'date': fmtDate(c.anniversary ?? c.createdAt, context.lang)}), style: TextStyle(color: Theme.of(context).colorScheme.onSurface.fade(0.7))),
        ]),
      ),
      const SizedBox(height: 12),
      AppCard(
        onTap: () async {
          final ctrl = TextEditingController(text: c.name);
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(ctx.t('space_name')),
              content: TextField(controller: ctrl, maxLength: 60),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('cancel'))),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('save'))),
              ],
            ),
          );
          if (ok == true) {
            try {
              await couple.update(name: ctrl.text.trim());
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          }
          ctrl.dispose();
        },
        child: Row(children: [const Icon(Icons.edit_outlined), const SizedBox(width: 12), Expanded(child: Text(context.t('space_name'))), const Icon(Icons.chevron_right)]),
      ),
      const SizedBox(height: 12),
      AppCard(
        onTap: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: c.anniversary ?? DateTime.now(),
            firstDate: DateTime(1950),
            lastDate: DateTime.now(),
          );
          if (d != null) {
            try {
              await couple.update(anniversary: d);
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          }
        },
        child: Row(children: [const Icon(Icons.event), const SizedBox(width: 12), Expanded(child: Text(context.t('anniversary'))), const Icon(Icons.chevron_right)]),
      ),
      const SizedBox(height: 24),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.error,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        icon: const Icon(Icons.link_off),
        label: Text(context.t('disconnect')),
        onPressed: () async {
          final ok = await confirm(context, title: context.t('disconnect'), message: context.t('disconnect_msg'), confirmLabel: context.t('disconnect'), danger: true);
          if (!ok) return;
          try {
            await couple.leave();
            if (context.mounted) showSnack(context, context.t('disconnected'));
          } catch (e) {
            if (context.mounted) showError(context, e);
          }
        },
      ),
    ]);
  }
}
