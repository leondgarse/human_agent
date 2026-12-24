import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/notifications.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

const _defaultMinutes = 19 * 60;

/// Profile setting: daily reminder on/off and its time.
class ReminderPanel extends ConsumerWidget {
  const ReminderPanel({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final notifier = ref.read(appProvider.notifier);
    if (!on) return notifier.setReminder(null);
    var ok = false;
    try {
      ok = await ref.read(notificationsProvider).request();
    } catch (e) {
      debugPrint('Reminders: $e');
    }
    ref.invalidate(notificationsAllowedProvider);
    // Stays on when refused, with a way to the system settings below.
    await notifier.setReminder(_defaultMinutes);
    if (!ok && context.mounted) {
      showToast(context, 'Notifications are off for this app');
    }
  }

  Future<void> _pick(BuildContext context, WidgetRef ref, int minutes) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (t == null) return;
    await ref
        .read(appProvider.notifier)
        .setReminder(t.hour * 60 + t.minute);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final minutes = ref.watch(appProvider).requireValue.reminderMinutes;
    final blocked = minutes != null &&
        ref.watch(notificationsAllowedProvider).value == false;
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            title: const Text('Daily reminder',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Only on days you haven’t met your goal',
                style: TextStyle(color: C.inkSoft)),
            activeThumbColor: C.primary,
            value: minutes != null,
            onChanged: (on) => _toggle(context, ref, on),
          ),
          if (minutes != null)
            ListTile(
              title: const Text('Time'),
              trailing: Text(
                TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60)
                    .format(context),
                style: const TextStyle(
                    color: C.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 16),
              ),
              onTap: () => _pick(context, ref, minutes),
            ),
          if (blocked)
            ListTile(
              leading: const Icon(Icons.notifications_off_rounded, color: C.bad),
              title: const Text('Notifications are off for this app'),
              subtitle: const Text('Tap to turn them on in settings',
                  style: TextStyle(color: C.inkSoft)),
              onTap: () => ref.read(notificationsProvider).openSettings(),
            ),
        ],
      ),
    );
  }
}
