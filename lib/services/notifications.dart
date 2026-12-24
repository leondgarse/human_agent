import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../state/reminders.dart';

/// Shows reminders with the system's notifications. Override in tests.
class Notifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  /// Called when a reminder is tapped while the app is running.
  VoidCallback? onTap;

  bool get supported =>
      !kIsWeb &&
      const {TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS}
          .contains(defaultTargetPlatform);

  Future<void> _init() => _ready ??= _plugin
      .initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          iOS: _darwin,
          macOS: _darwin,
        ),
        onDidReceiveNotificationResponse: (_) => onTap?.call(),
      )
      .then((_) {});

  // Permission is asked for when the learner turns reminders on.
  static const _darwin = DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
  );

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation();
  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation();
  MacOSFlutterLocalNotificationsPlugin? get _mac =>
      _plugin.resolvePlatformSpecificImplementation();

  /// Asks for permission if needed. Returns whether it is granted.
  Future<bool> request() async {
    await _init();
    return await _android?.requestNotificationsPermission() ??
        await _ios?.requestPermissions(alert: true, sound: true) ??
        await _mac?.requestPermissions(alert: true, sound: true) ??
        false;
  }

  Future<bool> allowed() async {
    await _init();
    return await _android?.areNotificationsEnabled() ??
        (await _ios?.checkPermissions())?.isEnabled ??
        (await _mac?.checkPermissions())?.isEnabled ??
        false;
  }

  Future<void> openSettings() async {
    await _init();
    await _plugin.openAppNotificationSettings();
  }

  /// Whether tapping a reminder started the app.
  Future<bool> launchedApp() async {
    await _init();
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp ?? false;
  }

  /// Replaces all reminders with [plan].
  Future<void> schedule(List<PlannedReminder> plan) async {
    await _init();
    // Also clears a reminder still showing: its text is out of date now.
    await _plugin.cancelAll();
    for (final (i, r) in plan.indexed) {
      await _plugin.zonedSchedule(
        id: i,
        title: r.title,
        body: r.body,
        // An exact moment, so UTC is enough and no zone database is needed.
        scheduledDate: tz.TZDateTime.from(r.when, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'reminders',
            'Reminders',
            channelDescription: 'Your daily practice reminder',
            category: AndroidNotificationCategory.reminder,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
        ),
        // A few minutes late is fine; exact alarms need a special permission.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}

final notificationsProvider = Provider<Notifications>((_) => Notifications());

/// Whether the system lets the app show notifications.
final notificationsAllowedProvider =
    FutureProvider<bool>((ref) => ref.watch(notificationsProvider).allowed());
