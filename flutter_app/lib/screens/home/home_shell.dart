import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../state/auth_controller.dart';
import '../../state/content_controller.dart';
import '../../state/other_controllers.dart';
import '../activities/activities_screen.dart';
import '../games/games_hub_screen.dart';
import '../memories/memories_screen.dart';
import '../profile/notifications_screen.dart';
import '../profile/profile_screen.dart';
import '../progress/progress_screen.dart';
import '../surprise/surprise_screen.dart';
import 'home_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  int index = 0;

  void go(int i) => setState(() => index = i);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final unread = context.watch<NotificationsController>().unread;
    final offline = context.select<ContentController, bool>((c) => c.offline);
    final titles = [
      context.t('nav_home'),
      context.t('nav_activities'),
      context.t('nav_surprise'),
      context.t('nav_games'),
      context.t('nav_memories'),
    ];
    final pages = <Widget>[
      HomeScreen(onNavigate: go),
      const ActivitiesScreen(),
      const SurpriseScreen(),
      const GamesHubScreen(),
      const MemoriesScreen(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[index]),
        actions: [
          IconButton(
            tooltip: context.t('progress'),
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProgressScreen())),
          ),
          IconButton(
            tooltip: context.t('notifications'),
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_none),
            ),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
              child: Avatar(path: auth.profile?.avatarPath, name: auth.displayName, size: 34),
            ),
          ),
        ],
      ),
      body: Column(children: [
        if (offline) const OfflineBanner(),
        Expanded(child: IndexedStack(index: index, children: pages)),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: go,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: context.t('nav_home')),
          NavigationDestination(icon: const Icon(Icons.grid_view_outlined), selectedIcon: const Icon(Icons.grid_view_rounded), label: context.t('nav_activities')),
          NavigationDestination(icon: const Icon(Icons.auto_awesome_outlined), selectedIcon: const Icon(Icons.auto_awesome), label: context.t('nav_surprise')),
          NavigationDestination(icon: const Icon(Icons.sports_esports_outlined), selectedIcon: const Icon(Icons.sports_esports), label: context.t('nav_games')),
          NavigationDestination(icon: const Icon(Icons.photo_album_outlined), selectedIcon: const Icon(Icons.photo_album), label: context.t('nav_memories')),
        ],
      ),
    );
  }
}
