import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/api.dart';
import 'errors.dart';
import 'strings.dart';
import 'theme.dart';
import 'utils.dart';

void showSnack(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? Theme.of(context).colorScheme.error : null,
  ));
}

void showError(BuildContext context, Object e) => showSnack(context, errText(context, e), error: true);

String errText(BuildContext context, Object e) {
  final k = errorKey(e);
  return k.startsWith('err_') || k.startsWith('v_') ? context.t(k) : k;
}

Future<bool> confirm(BuildContext context, {required String title, required String message, String? confirmLabel, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('cancel'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel ?? ctx.t('confirm')),
        ),
      ],
    ),
  );
  return r ?? false;
}

class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.loading = false, this.icon});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Opacity(
      opacity: enabled || loading ? 1 : 0.5,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF8E3B5A), Color(0xFFB0626F)]),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: AppColors.wine.fade(0.3), blurRadius: 14, offset: const Offset(0, 6))],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: enabled ? onPressed : null,
            child: Container(
              height: 54,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: loading
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (icon != null) ...[Icon(icon, color: Colors.white, size: 20), const SizedBox(width: 8)],
                      Flexible(
                        child: Text(label,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: color ?? cs.surface,
      borderRadius: BorderRadius.circular(22),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: cs.onSurface.fade(0.07)),
            boxShadow: [BoxShadow(color: Colors.black.fade(0.04), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: child,
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleLarge)),
          if (trailing != null) trailing!,
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.actionLabel, this.onAction});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primary.fade(0.12)),
            child: Icon(icon, size: 40, color: cs.primary),
          ),
          const SizedBox(height: 18),
          Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(message!, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurface.fade(0.7))),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 20),
            SizedBox(width: 240, child: PrimaryButton(label: actionLabel!, onPressed: onAction)),
          ],
        ]),
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) => const Center(child: _Pulse());
}

class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: Tween(begin: 0.8, end: 1.15).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
        child: Icon(Icons.favorite, size: 44, color: Theme.of(context).colorScheme.primary),
      );
}

class ErrorView extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const ErrorView({super.key, required this.error, required this.onRetry});
  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.cloud_off,
        title: context.t('something_wrong'),
        message: errText(context, error),
        actionLabel: context.t('retry'),
        onAction: onRetry,
      );
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        color: AppColors.gold.fade(0.25),
        child: Row(children: [
          const Icon(Icons.wifi_off, size: 16),
          const SizedBox(width: 8),
          Expanded(child: Text(context.t('offline_banner'), style: const TextStyle(fontSize: 12))),
        ]),
      );
}

class AppTextField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final bool obscure;
  final TextInputType? keyboard;
  final String? Function(String?)? validator;
  final int maxLines;
  final int? maxLength;
  final TextInputAction? action;
  final bool enabled;
  final void Function(String)? onSubmitted;
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.icon,
    this.obscure = false,
    this.keyboard,
    this.validator,
    this.maxLines = 1,
    this.maxLength,
    this.action,
    this.enabled = true,
    this.onSubmitted,
  });
  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _hide = widget.obscure;
  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _hide,
      keyboardType: widget.keyboard,
      maxLines: _hide ? 1 : widget.maxLines,
      maxLength: widget.maxLength,
      enabled: widget.enabled,
      textInputAction: widget.action,
      onFieldSubmitted: widget.onSubmitted,
      validator: (v) {
        final k = widget.validator?.call(v);
        return k == null ? null : context.t(k);
      },
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: widget.icon == null ? null : Icon(widget.icon),
        suffixIcon: widget.obscure
            ? IconButton(
                icon: Icon(_hide ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _hide = !_hide),
              )
            : null,
      ),
    );
  }
}

/// Illustrated placeholder used for categories/activities: layered gradient
/// with soft shapes and a large icon. Replaced by an uploaded illustration
/// when the admin sets `image_path`.
class CategoryArt extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String? imagePath;
  final double radius;
  final double? height;
  const CategoryArt({super.key, required this.color, required this.icon, this.imagePath, this.radius = 20, this.height});

  @override
  Widget build(BuildContext context) {
    final hsl = HSLColor.fromColor(color);
    final dark = hsl.withLightness((hsl.lightness - 0.18).clamp(0.1, 0.9)).toColor();
    final light = hsl.withLightness((hsl.lightness + 0.12).clamp(0.1, 0.9)).toColor();
    Widget art = CustomPaint(
      painter: _ArtPainter(light, dark),
      child: Center(child: Icon(icon, size: (height ?? 120) * 0.42, color: Colors.white.fade(0.92))),
    );
    if (imagePath != null) {
      // 'activity-images/<file>' lives in the activity-images bucket; anything
      // else is a legacy path in the illustrations bucket.
      const prefix = 'activity-images/';
      final isActivity = imagePath!.startsWith(prefix);
      final bucket = isActivity ? 'activity-images' : 'illustrations';
      final objectPath = isActivity ? imagePath!.substring(prefix.length) : imagePath!;
      final url = Supabase.instance.client.storage.from(bucket).getPublicUrl(objectPath);
      final px = ((height ?? 120) * MediaQuery.devicePixelRatioOf(context)).round().clamp(96, 1200);
      art = CachedNetworkImage(
        imageUrl: url,
        cacheKey: '$bucket/$objectPath',
        fit: BoxFit.cover,
        width: double.infinity,
        height: height,
        memCacheWidth: px,
        fadeInDuration: const Duration(milliseconds: 180),
        placeholder: (_, __) => art,
        errorWidget: (_, __, ___) => art,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(height: height, width: double.infinity, child: art),
    );
  }
}

class _ArtPainter extends CustomPainter {
  final Color a, b;
  _ArtPainter(this.a, this.b);
  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.drawRect(rect, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b]).createShader(rect));
    final p = Paint()..color = Colors.white.fade(0.10);
    canvas.drawCircle(Offset(s.width * 0.85, s.height * 0.15), s.shortestSide * 0.55, p);
    canvas.drawCircle(Offset(s.width * 0.1, s.height * 0.95), s.shortestSide * 0.45, p);
    final q = Paint()..color = Colors.white.fade(0.07);
    canvas.drawCircle(Offset(s.width * 0.5, s.height * 0.5), s.shortestSide * 0.7 * math.max(0.6, 1), q);
  }

  @override
  bool shouldRepaint(covariant _ArtPainter old) => old.a != a || old.b != b;
}

/// Private Supabase Storage image (signed URL, cached by path).
class SignedImage extends StatefulWidget {
  final String bucket, path;
  final BoxFit fit;
  final double? height, width;
  const SignedImage({super.key, required this.bucket, required this.path, this.fit = BoxFit.cover, this.height, this.width});
  @override
  State<SignedImage> createState() => _SignedImageState();
}

class _SignedImageState extends State<SignedImage> {
  Future<String>? _f;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _f ??= context.read<Api>().signedUrl(widget.bucket, widget.path);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ph = Container(height: widget.height, width: widget.width, color: cs.primary.fade(0.08), child: Icon(Icons.image, color: cs.primary.fade(0.4)));
    return FutureBuilder<String>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData) return ph;
        return CachedNetworkImage(
          imageUrl: snap.data!,
          cacheKey: '${widget.bucket}/${widget.path}',
          fit: widget.fit,
          height: widget.height,
          width: widget.width,
          memCacheWidth: 900,
          placeholder: (_, __) => ph,
          errorWidget: (_, __, ___) => Container(height: widget.height, width: widget.width, color: cs.primary.fade(0.08), child: const Icon(Icons.broken_image)),
        );
      },
    );
  }
}

class Avatar extends StatelessWidget {
  final String? path;
  final String name;
  final double size;
  const Avatar({super.key, this.path, required this.name, this.size = 44});
  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '♥' : String.fromCharCode(name.trim().runes.first).toUpperCase();
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: AppColors.hero),
      child: Text(initial, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.4)),
    );
    if (path == null) return fallback;
    return ClipOval(child: SizedBox(width: size, height: size, child: SignedImage(bucket: 'avatars', path: path!, width: size, height: size)));
  }
}

class FadeIn extends StatelessWidget {
  final Widget child;
  final int delayMs;
  const FadeIn({super.key, required this.child, this.delayMs = 0});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 450 + delayMs),
        curve: Curves.easeOutCubic,
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: c)),
        child: child,
      );
}

class Pill extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? color;
  const Pill(this.text, {super.key, this.icon, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.fade(0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: c), const SizedBox(width: 4)],
        Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c)),
      ]),
    );
  }
}

class GradientScaffold extends StatelessWidget {
  final Widget child;
  const GradientScaffold({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: AppColors.hero),
          child: SafeArea(child: child),
        ),
      );
}
