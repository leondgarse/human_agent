import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/notifications.dart';
import '../state/app_state.dart';
import '../state/progress.dart';
import '../state/reminders.dart';
import 'shell.dart';

/// Keeps the scheduled reminders in step with progress, and "today" in step
/// with the clock when the app comes back after midnight.
class ReminderSync extends ConsumerStatefulWidget {
  final Widget child;

  const ReminderSync({super.key, required this.child});

  @override
  ConsumerState<ReminderSync> createState() => _ReminderSyncState();
}

class _ReminderSyncState extends ConsumerState<ReminderSync> {
  late final AppLifecycleListener _lifecycle;
  bool _running = false;
  bool _again = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () {
      ref.invalidate(todayProvider);
      if (_reminder == null) return;
      ref.invalidate(notificationsAllowedProvider);
      _sync();
    });
    ref.listenManual(appProvider, (prev, next) {
      final before = prev?.value, after = next.value;
      if (after == null || identical(before, after)) return;
      // Leave the plugin alone unless reminders are, or were, on.
      if (after.reminderMinutes == null && before?.reminderMinutes == null) {
        return;
      }
      if (before == null) _start();
      _sync();
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  int? get _reminder => ref.read(appProvider).value?.reminderMinutes;

  Notifications get _notifications => ref.read(notificationsProvider);

  void _openToday() {
    if (mounted) ref.read(tabProvider.notifier).go(AppTab.today);
  }

  Future<void> _start() async {
    if (!_notifications.supported) return;
    try {
      if (await _notifications.launchedApp()) _openToday();
    } catch (e) {
      debugPrint('Reminders: $e');
    }
  }

  /// One run at a time; changes during a run lead to one more.
  Future<void> _sync() async {
    if (!_notifications.supported) return;
    _again = true;
    if (_running) return;
    _running = true;
    try {
      while (_again && mounted) {
        _again = false;
        _notifications.onTap = _openToday;
        final AppData data = ref.read(appProvider).requireValue;
        await _notifications.schedule(planReminders(data,
            ref.read(installedSkillsProvider), ref.read(clockProvider)()));
      }
    } catch (e) {
      debugPrint('Reminders: $e');
    } finally {
      _running = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
