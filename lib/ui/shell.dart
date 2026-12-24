import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/app_state.dart';
import 'explore_tab.dart';
import 'learn_tab.dart';
import 'log_tab.dart';
import 'profile_tab.dart';
import 'reminder_sync.dart';
import 'today_tab.dart';
import 'theme.dart';

enum AppTab { learn, today, log, explore, profile }

class TabNotifier extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.learn;

  void go(AppTab tab) => state = tab;
}

final tabProvider = NotifierProvider<TabNotifier, AppTab>(TabNotifier.new);

class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final tab = ref.watch(tabProvider);

    if (!app.hasValue) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final due = ref.watch(dueCountProvider);

    return ReminderSync(
      child: Scaffold(
        body: IndexedStack(
          index: tab.index,
          children: const [
            LearnTab(),
            TodayTab(),
            LogTab(),
            ExploreTab(),
            ProfileTab(),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: C.line)),
          ),
          child: NavigationBar(
            selectedIndex: tab.index,
            onDestinationSelected: (i) =>
                ref.read(tabProvider.notifier).go(AppTab.values[i]),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.route_outlined),
                selectedIcon: Icon(Icons.route_rounded),
                label: 'Learn',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: due > 0,
                  label: Text('$due'),
                  child: const Icon(Icons.today_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: due > 0,
                  label: Text('$due'),
                  child: const Icon(Icons.today_rounded),
                ),
                label: 'Today',
              ),
              const NavigationDestination(
                icon: Icon(Icons.insights_outlined),
                selectedIcon: Icon(Icons.insights_rounded),
                label: 'Log',
              ),
              const NavigationDestination(
                icon: Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore_rounded),
                label: 'Explore',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
