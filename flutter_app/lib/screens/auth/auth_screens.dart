import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/env.dart';
import '../../core/errors.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../services/api.dart';
import '../../state/auth_controller.dart';

class _AuthFrame extends StatelessWidget {
  final String title, subtitle;
  final Widget child;
  final bool showBack;
  const _AuthFrame({required this.title, required this.subtitle, required this.child, this.showBack = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: showBack ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.hero),
                    child: const Icon(Icons.favorite, color: Colors.white, size: 38),
                  ),
                ),
                const SizedBox(height: 20),
                Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 6),
                Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.fade(0.7))),
                const SizedBox(height: 28),
                child,
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  String? _unconfirmedEmail;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _unconfirmedEmail = null;
    });
    try {
      await context.read<AuthController>().signIn(_email.text, _pass.text);
    } catch (e) {
      if (!mounted) return;
      if (errorKey(e) == 'err_email_not_confirmed') setState(() => _unconfirmedEmail = _email.text.trim());
      showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    try {
      await context.read<Api>().signInWithGoogle();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: context.t('welcome_back'),
      subtitle: context.t('login_sub'),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(controller: _email, label: context.t('email'), icon: Icons.mail_outline, keyboard: TextInputType.emailAddress, validator: validateEmail, action: TextInputAction.next),
          const SizedBox(height: 14),
          AppTextField(controller: _pass, label: context.t('password'), icon: Icons.lock_outline, obscure: true, validator: validateRequired, action: TextInputAction.done, onSubmitted: (_) => _submit()),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ForgotPasswordScreen(initialEmail: _email.text))),
              child: Text(context.t('forgot_password')),
            ),
          ),
          if (_unconfirmedEmail != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.mark_email_unread_outlined),
                label: Text(context.t('resend_verification')),
                onPressed: () async {
                  try {
                    await context.read<Api>().resendVerification(_unconfirmedEmail!);
                    if (mounted) showSnack(context, context.t('verification_sent'));
                  } catch (e) {
                    if (mounted) showError(context, e);
                  }
                },
              ),
            ),
          PrimaryButton(label: context.t('log_in'), loading: _busy, onPressed: _submit),
          if (Env.googleEnabled) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
              icon: const Icon(Icons.g_mobiledata, size: 30),
              label: Text(context.t('continue_google')),
              onPressed: _google,
            ),
          ],
          const SizedBox(height: 18),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(context.t('no_account')),
            TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SignUpScreen())), child: Text(context.t('sign_up'))),
          ]),
        ]),
      ),
    );
  }
}

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  bool _busy = false;
  bool _adult = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _pass.dispose();
    _pass2.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_adult) {
      showSnack(context, context.t('confirm_adult'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final signedIn = await context.read<AuthController>().signUp(_email.text, _pass.text, _name.text);
      if (!mounted) return;
      if (signedIn) {
        Navigator.of(context).popUntil((r) => r.isFirst);
      } else {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => CheckEmailScreen(email: _email.text.trim())));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      showBack: true,
      title: context.t('create_account'),
      subtitle: context.t('signup_sub'),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(controller: _name, label: context.t('your_name'), icon: Icons.person_outline, validator: validateRequired, action: TextInputAction.next, maxLength: 60),
          const SizedBox(height: 6),
          AppTextField(controller: _email, label: context.t('email'), icon: Icons.mail_outline, keyboard: TextInputType.emailAddress, validator: validateEmail, action: TextInputAction.next),
          const SizedBox(height: 14),
          AppTextField(controller: _pass, label: context.t('password'), icon: Icons.lock_outline, obscure: true, validator: validatePassword, action: TextInputAction.next),
          const SizedBox(height: 14),
          AppTextField(
            controller: _pass2,
            label: context.t('confirm_password'),
            icon: Icons.lock_outline,
            obscure: true,
            validator: (v) => v != _pass.text ? 'v_password_match' : null,
            action: TextInputAction.done,
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _adult,
            onChanged: (v) => setState(() => _adult = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(context.t('adult_confirm'), style: const TextStyle(fontSize: 13)),
          ),
          const SizedBox(height: 8),
          PrimaryButton(label: context.t('sign_up'), loading: _busy, onPressed: _submit),
        ]),
      ),
    );
  }
}

class CheckEmailScreen extends StatelessWidget {
  final String email;
  const CheckEmailScreen({super.key, required this.email});
  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: context.t('check_email'),
      subtitle: context.t('check_email_sub', {'email': email}),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.refresh),
          label: Text(context.t('resend_verification')),
          onPressed: () async {
            try {
              await context.read<Api>().resendVerification(email);
              if (context.mounted) showSnack(context, context.t('verification_sent'));
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          },
        ),
        const SizedBox(height: 12),
        PrimaryButton(label: context.t('back_to_login'), onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst)),
      ]),
    );
  }
}

/// Shown for a signed-in user whose address is not verified (rare; e.g. a
/// project that enabled confirmation after the account was created).
class VerifyEmailScreen extends StatelessWidget {
  const VerifyEmailScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final email = auth.user?.email ?? '';
    return _AuthFrame(
      title: context.t('verify_email'),
      subtitle: context.t('check_email_sub', {'email': email}),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.refresh),
          label: Text(context.t('resend_verification')),
          onPressed: () async {
            try {
              await context.read<Api>().resendVerification(email);
              if (context.mounted) showSnack(context, context.t('verification_sent'));
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          },
        ),
        const SizedBox(height: 12),
        PrimaryButton(label: context.t('log_out'), onPressed: () => auth.signOut()),
      ]),
    );
  }
}

class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<Api>().resetPassword(_email.text);
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      showBack: true,
      title: context.t('reset_password'),
      subtitle: _sent ? context.t('reset_sent') : context.t('reset_sub'),
      child: _sent
          ? PrimaryButton(label: context.t('back_to_login'), onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst))
          : Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppTextField(controller: _email, label: context.t('email'), icon: Icons.mail_outline, keyboard: TextInputType.emailAddress, validator: validateEmail, onSubmitted: (_) => _submit()),
                const SizedBox(height: 18),
                PrimaryButton(label: context.t('send_reset_link'), loading: _busy, onPressed: _submit),
              ]),
            ),
    );
  }
}

/// Opened by the password-recovery deep link from the reset e-mail.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});
  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _pass.dispose();
    _pass2.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<Api>().updatePassword(_pass.text);
      if (!mounted) return;
      showSnack(context, context.t('password_updated'));
      await context.read<AuthController>().finishRecovery();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: context.t('new_password'),
      subtitle: context.t('new_password_sub'),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(controller: _pass, label: context.t('new_password'), icon: Icons.lock_outline, obscure: true, validator: validatePassword, action: TextInputAction.next),
          const SizedBox(height: 14),
          AppTextField(controller: _pass2, label: context.t('confirm_password'), icon: Icons.lock_outline, obscure: true, validator: (v) => v != _pass.text ? 'v_password_match' : null),
          const SizedBox(height: 18),
          PrimaryButton(label: context.t('save'), loading: _busy, onPressed: _submit),
        ]),
      ),
    );
  }
}
