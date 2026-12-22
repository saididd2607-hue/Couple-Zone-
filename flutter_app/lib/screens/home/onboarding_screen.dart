import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../state/settings_controller.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _i = 0;

  static const _icons = [Icons.favorite, Icons.auto_awesome, Icons.sports_esports, Icons.photo_album];
  static const _colors = [Color(0xFFB03A5B), Color(0xFFD1802F), Color(0xFF3F7C85), Color(0xFF6D3B6B)];

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _finish() => context.read<SettingsController>().markOnboardingSeen();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final last = _i == 3;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [ButtonSegment(value: 'en', label: Text('EN')), ButtonSegment(value: 'sw', label: Text('SW'))],
                selected: {settings.settings.language},
                onSelectionChanged: (s) => settings.setLanguage(s.first),
              ),
              const Spacer(),
              TextButton(onPressed: _finish, child: Text(context.t('skip'))),
            ]),
          ),
          Expanded(
            child: PageView.builder(
              controller: _page,
              itemCount: 4,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  CategoryArt(color: _colors[i], icon: _icons[i], height: 260, radius: 36),
                  const SizedBox(height: 36),
                  Text(context.t('onb_title_$i'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 12),
                  Text(context.t('onb_body_$i'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, height: 1.45, color: Theme.of(context).colorScheme.onSurface.fade(0.75))),
                ]),
              ),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 4; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.all(4),
                width: i == _i ? 26 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _i ? AppColors.wine : AppColors.wine.fade(0.25),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 28),
            child: PrimaryButton(
              label: last ? context.t('get_started') : context.t('next'),
              onPressed: () {
                if (last) {
                  _finish();
                } else {
                  _page.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
                }
              },
            ),
          ),
        ]),
      ),
    );
  }
}
