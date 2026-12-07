import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/app_state.dart';
import 'explore_tab.dart';
import 'learn_tab.dart';
import 'practice_tab.dart';
import 'profile_tab.dart';

enum AppTab { learn, practice, explore, profile }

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

    return Scaffold(
      body: IndexedStack(
        index: tab.index,
        children: const [LearnTab(), PracticeTab(), ExploreTab(), ProfileTab()],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFFE6E6E1), width: 2)),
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
                child: const Icon(Icons.fitness_center_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: due > 0,
                label: Text('$due'),
                child: const Icon(Icons.fitness_center_rounded),
              ),
              label: 'Practice',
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
    );
  }
}
