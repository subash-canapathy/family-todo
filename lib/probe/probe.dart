import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'windows_window.dart';

/// What the free builds allow (issue #79, task 1.2d): each call tries one thing and writes down
/// what the system answered. Throwaway: the real code comes with stories 7.1 to 7.3, 11.1 and 12.3.
class Probe extends ChangeNotifier {
  /// Time to close the app before the notification or alarm is due.
  static const wait = Duration(seconds: 20);
  static const alarmWait = Duration(seconds: 60);

  static const channel = MethodChannel('family_todo/probe');

  final lines = <String>[];

  void _log(String line) {
    lines.add(line);
    // The CI scripts read this. Android has no visible output, so they read the screen there.
    if (!Platform.isAndroid) stdout.writeln('probe: $line');
    notifyListeners();
  }

  Map<String, FlutterSecureStorage> get _stores =>
      defaultTargetPlatform == TargetPlatform.macOS
      ? const {
          // The login keychain comes last: it can open a password window and wait for ever.
          'data protection keychain': FlutterSecureStorage(),
          'login keychain': FlutterSecureStorage(
            mOptions: MacOsOptions(usesDataProtectionKeychain: false),
          ),
        }
      : const {'safe store': FlutterSecureStorage()};

  Future<void> saveSecrets() async {
    for (final MapEntry(key: name, value: store) in _stores.entries) {
      final secret = 'made-up-${Random.secure().nextInt(1 << 32)}';
      try {
        await store.write(key: 'probe $name', value: secret);
        _log('saved in $name: $secret');
      } on PlatformException catch (error) {
        _log('could not save in $name: ${error.code} ${error.message}');
      }
    }
  }

  Future<void> readSecrets() async {
    for (final MapEntry(key: name, value: store) in _stores.entries) {
      try {
        final secret = await store.read(key: 'probe $name');
        _log('read from $name: ${secret ?? 'nothing there'}');
      } on PlatformException catch (error) {
        _log('could not read from $name: ${error.code} ${error.message}');
      }
    }
  }

  /// Windows and macOS: the app stays alive, without a window, until the notification is out.
  Future<void> notifyWithWindowClosed() async {
    final plugin = FlutterLocalNotificationsPlugin();
    final bool? ready;
    try {
      ready = await plugin.initialize(
        settings: const InitializationSettings(
          macOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
          ),
          // Not the IDs of the real app: Windows remembers these on the computer.
          windows: WindowsInitializationSettings(
            appName: 'Family ToDo',
            appUserModelId: 'SubashCanapathy.FamilyToDo.Probe',
            guid: '6f0c2f0e-5b0e-4a55-9d0c-3d2b7f6a1c79',
          ),
        ),
      );
    } on Object catch (error) {
      return _log('notifications could not start: $error');
    }
    _log('notifications ready: $ready');
    // On macOS the answer is about the permission, which comes later.
    if (ready != true && !Platform.isMacOS) return;

    var closed = false;
    final listener = AppLifecycleListener(
      onExitRequested: () async {
        closed = true;
        if (Platform.isWindows) hideAppWindow();
        _log('window closed, app still running');
        return AppExitResponse.cancel;
      },
    );
    final due = DateTime.now().add(wait);
    _log('close the window now, a notification comes in ${wait.inSeconds} s');

    final mac = plugin
        .resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin
        >();
    if (mac != null) {
      // Not awaited: the answer comes only when a person clicks.
      unawaited(
        mac
            .requestPermissions(alert: true, sound: true)
            .then((allowed) => _log('permission asked, allowed: $allowed'))
            .catchError((Object error) => _log('permission failed: $error')),
      );
    }

    await Future<void>.delayed(due.difference(DateTime.now()));
    final late = DateTime.now().difference(due).inMilliseconds;
    _log('due, $late ms late, window closed: $closed');
    try {
      await plugin.show(
        id: 1,
        title: 'Family ToDo test',
        body: 'Made-up reminder: buy oat milk',
        notificationDetails: const NotificationDetails(
          macOS: DarwinNotificationDetails(),
          windows: WindowsNotificationDetails(),
        ),
      );
      _log('notification handed over');
      // On Windows a background thread sends it, and never reports a failure.
      await Future<void>.delayed(const Duration(seconds: 3));
      if (mac != null) {
        final options = await mac.checkPermissions();
        final shown = await plugin.getActiveNotifications();
        _log(
          'allowed: ${options?.isEnabled}, in Notification Center: ${shown.length}',
        );
      }
    } on Object catch (error) {
      _log('notification failed: $error');
    }
    listener.dispose();
    // There is no icon to bring the window back with, so don't stay behind unseen.
    if (closed) {
      _log('done');
      await ServicesBinding.instance.exitApplication(AppExitType.required);
    }
  }

  /// Android: our own Kotlin alarm, which needs no running app.
  Future<void> setAlarm() => _askAndroid('setAlarm', alarmWait.inSeconds);
  Future<void> openAlarmSettings() => _askAndroid('openAlarmSettings');
  Future<void> addWidget() => _askAndroid('addWidget');
  Future<void> lastAlarm() => _askAndroid('lastAlarm');

  Future<void> _askAndroid(String method, [Object? argument]) async {
    try {
      _log('${await channel.invokeMethod<String>(method, argument)}');
    } on PlatformException catch (error) {
      _log('$method failed: ${error.message}');
    }
  }

  /// For the CI scripts: `--probe=save`, `--probe=read` or `--probe=notify` on the command line.
  Future<void> run(String check) async {
    switch (check) {
      case 'save':
        await saveSecrets();
      case 'read':
        await readSecrets();
      case 'notify':
        return notifyWithWindowClosed();
      default:
        _log('unknown check: $check');
    }
    _log('done');
    await stdout.flush();
    exit(0);
  }
}
