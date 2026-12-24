import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/env.dart';
import 'core/strings.dart';
import 'core/theme.dart';
import 'core/ui.dart';
import 'screens/auth/auth_screens.dart';
import 'screens/home/home_shell.dart';
import 'screens/home/onboarding_screen.dart';
import 'screens/home/splash_screen.dart';
import 'services/api.dart';
import 'services/local_store.dart';
import 'services/notification_service.dart';
import 'state/auth_controller.dart';
import 'state/content_controller.dart';
import 'state/couple_controller.dart';
import 'state/invite_link_controller.dart';
import 'screens/couple/couple_screen.dart';
import 'state/other_controllers.dart';
import 'state/settings_controller.dart';

class CoupleZoneApp extends StatefulWidget {
  final SharedPreferences prefs;
  const CoupleZoneApp({super.key, required this.prefs});
  @override
  State<CoupleZoneApp> createState() => _CoupleZoneAppState();
}

class _CoupleZoneAppState extends State<CoupleZoneApp> {
  late final LocalStore store = LocalStore(widget.prefs);
  late final Api api = Api();
  late final NotificationService notifier = NotificationService();
  late final SettingsController settings = SettingsController(store, api, notifier);
  late final InviteLinkController inviteLinks = InviteLinkController(widget.prefs);
  AuthController? auth;
  CoupleController? couple;
  ContentController? content;
  ProgressController? progress;
  NotificationsController? notifications;
  MemoriesController? memories;

  @override
  void initState() {
    super.initState();
    if (Env.isConfigured) {
      auth = AuthController(api);
      couple = CoupleController(api);
      content = ContentController(api, store);
      progress = ProgressController(api);
      notifications = NotificationsController(api);
      memories = MemoriesController(api);
      inviteLinks.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<Api>.value(value: api),
        Provider<LocalStore>.value(value: store),
        Provider<NotificationService>.value(value: notifier),
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<InviteLinkController>.value(value: inviteLinks),
        if (Env.isConfigured) ...[
          ChangeNotifierProvider<AuthController>.value(value: auth!),
          ChangeNotifierProvider<CoupleController>.value(value: couple!),
          ChangeNotifierProvider<ContentController>.value(value: content!),
          ChangeNotifierProvider<ProgressController>.value(value: progress!),
          ChangeNotifierProvider<NotificationsController>.value(value: notifications!),
          ChangeNotifierProvider<MemoriesController>.value(value: memories!),
        ],
      ],
      child: Consumer<SettingsController>(
        builder: (context, s, _) => MaterialApp(
          title: 'Couple Zone',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: s.themeMode,
          locale: s.locale,
          supportedLocales: const [Locale('en'), Locale('sw')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Env.isConfigured ? const _Root() : const SetupRequiredScreen(),
        ),
      ),
    );
  }
}

/// Decides what to show: splash -> onboarding -> auth -> app, and wires the
/// controllers together whenever the signed-in user changes.
class _Root extends StatefulWidget {
  const _Root();
  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> with WidgetsBindingObserver {
  String? _bootedFor;
  bool _minSplash = false;
  bool _openingInvite = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final auth = context.read<AuthController>();
    auth.init();
    auth.addListener(_onAuth);
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _minSplash = true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    context.read<AuthController>().removeListener(_onAuth);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _bootedFor != null) {
      context.read<CoupleController>().load(silent: true);
      context.read<ContentController>().load();
      context.read<ProgressController>().load();
    }
  }

  Future<void> _onAuth() async {
    final auth = context.read<AuthController>();
    final uid = auth.userId;
    if (uid == _bootedFor || auth.initializing) return;
    _bootedFor = uid;
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    final couple = context.read<CoupleController>();
    final content = context.read<ContentController>();
    final progress = context.read<ProgressController>();
    final notes = context.read<NotificationsController>();
    final memories = context.read<MemoriesController>();
    final settings = context.read<SettingsController>();
    final notifier = context.read<NotificationService>();
    if (uid == null) {
      couple.reset();
      content.reset();
      progress.reset();
      notes.reset();
      memories.reset();
      await notifier.cancelDaily();
      return;
    }
    await settings.loadRemote();
    await content.load();
    await couple.start(uid);
    progress.load();
    memories.load();
    notes.onNew = (n) {
      final st = settings.settings;
      if (!st.notifyPartner && n.type != 'invite_accepted' && n.type != 'partner_joined' && n.type != 'invite_rejected') return;
      if (!st.notifyInvites && (n.type == 'partner_joined' || n.type == 'invite_rejected' || n.type == 'partner_disconnected')) return;
      final t = Strings.notification(st.language, n);
      notifier.showNow(n.id.hashCode & 0x7fffffff, t.$1, t.$2);
    };
    notes.start();
    if (settings.settings.notifyDaily) {
      await notifier.requestPermission();
    }
    await settings.rescheduleDaily(content, signedIn: true);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final settings = context.watch<SettingsController>();
    Widget page;
    if (auth.initializing || !_minSplash) {
      page = const SplashScreen(key: ValueKey('splash'));
    } else if (!settings.onboardingSeen) {
      page = const OnboardingScreen(key: ValueKey('onboarding'));
    } else if (auth.recovering) {
      page = const ResetPasswordScreen(key: ValueKey('reset'));
    } else if (!auth.signedIn) {
      page = const LoginScreen(key: ValueKey('login'));
    } else if (!auth.verified) {
      page = const VerifyEmailScreen(key: ValueKey('verify'));
    } else {
      page = const HomeShell(key: ValueKey('home'));
      final links = context.watch<InviteLinkController>();
      if (links.pending != null && !_openingInvite) {
        _openingInvite = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final code = links.pending;
          links.clear();
          _openingInvite = false;
          if (code == null) return;
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => CoupleScreen(initialCode: code)));
        });
      }
    }
    return AnimatedSwitcher(duration: const Duration(milliseconds: 500), child: page);
  }
}

class SetupRequiredScreen extends StatelessWidget {
  const SetupRequiredScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.settings_suggest,
          title: context.t('setup_title'),
          message: context.t('setup_message'),
        ),
      ),
    );
  }
}
