import 'dart:io';
import 'dart:ui';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide Message;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:nextfit_brand/nextfit_brand.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

import '../brand/brand.dart';
import '../data/db.dart';
import '../engine/rules.dart';
import 'core.dart';
import 'http_server.dart';
import 'ports.dart';
import 'sync.dart';
import 'update.dart';

const _alarmId = 3, _done = 'done', _later = 'later';
const _store = FlutterSecureStorage();

Future<(String, String)?> readServer() async {
  final a = await _store.read(key: 'address'), t = await _store.read(key: 'token');
  return a == null || t == null ? null : (a, t);
}

Future<void> saveServer(String address, String token) async {
  await _store.write(key: 'address', value: HttpServerApi.clean(address).toString());
  await _store.write(key: 'token', value: token.trim());
}

/// The parts that belong together, for a screen or for a background run.
class App {
  App(this.core, this.files);
  final Core core;
  final Directory files;

  static Future<App> open() async => App(Core(AppDb.onPhone(), AndroidPhone()), await getApplicationSupportDirectory());

  Future<Sync?> sync() async {
    final s = await readServer();
    return s == null ? null : Sync(core, HttpServerApi(s.$1, s.$2), files);
  }

  Future<Updater?> updater() async {
    final s = await readServer();
    return s == null ? null : Updater(HttpServerApi(s.$1, s.$2), core.db, files, const AndroidInstaller());
  }
}

class AndroidInstaller implements Installer {
  const AndroidInstaller();
  static const _channel = MethodChannel('nextfit/update');

  @override
  Future<(String, int)> version() async {
    final v = await _channel.invokeMapMethod<String, Object>('version');
    return (v!['name'] as String, (v['build'] as num).toInt());
  }

  @override
  Future<bool> allowed() async => await _channel.invokeMethod<bool>('allowed') ?? false;
  @override
  Future<void> askToAllow() => _channel.invokeMethod('askToAllow');
  @override
  Future<void> install(String path) => _channel.invokeMethod('install', {'path': path});
}

/// "NextFit 1.6.0 is ready": tapping it opens the update in the app.
Future<void> notifyUpdate(AppRelease r) => AndroidPhone.notifications.show(
    id: 6, title: 'NextFit ${r.version} is ready', body: r.notes.isEmpty ? 'Tap to update. Your clothes and plans stay.' : '${r.notes} Tap to update.', payload: 'update',
    notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails('updates', 'App updates', channelDescription: 'When a new NextFit is ready or installed', icon: 'ic_stat_classic')));

class AndroidPhone implements Phone {
  static final notifications = FlutterLocalNotificationsPlugin();

  static Future<void> init({void Function(NotificationResponse)? onTap}) => notifications.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_classic')),
      onDidReceiveNotificationResponse: onTap, onDidReceiveBackgroundNotificationResponse: onButton);

  static NotificationDetails details(Message m) => NotificationDetails(
      android: m.ironing == null
          ? AndroidNotificationDetails('outfit', 'Tomorrow\'s outfit', channelDescription: 'Every evening at 7', importance: Importance.high, priority: Priority.high,
              icon: m.logo.notificationIcon, color: m.logo.line, styleInformation: const BigTextStyleInformation(''))
          : AndroidNotificationDetails('ironing', 'Ironing reminders', channelDescription: 'Every hour until it is done', importance: Importance.high, priority: Priority.high,
              icon: m.logo.notificationIcon, color: m.logo.line, timeoutAfter: m.gone?.inMilliseconds,
              actions: const [AndroidNotificationAction(_done, 'Done', cancelNotification: true), AndroidNotificationAction(_later, 'Remind later', cancelNotification: true)]));

  @override
  Future<void> schedule(List<Message> messages) async {
    await notifications.cancelAllPendingNotifications();
    // A reminder that is still showing for clothes that are ironed by now has to go.
    final open = {for (final m in messages) if (m.ironing != null) m.ironing};
    for (final n in await notifications.getActiveNotifications()) {
      final p = n.payload ?? '';
      if (n.id != null && p.startsWith('iron:') && !open.contains(p.substring(5))) await notifications.cancel(id: n.id!);
    }
    final exact = await exactAlarms();
    for (final m in messages) {
      await notifications.zonedSchedule(
          id: m.id, title: m.title, body: m.body, payload: m.ironing == null ? 'home' : 'iron:${m.ironing}',
          scheduledDate: tz.TZDateTime.from(m.at, tz.UTC), notificationDetails: details(m),
          androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android => notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Asked here and not through permission_handler: that one only knows the permission of Android 12, which newer versions do not use.
  static Future<bool> exactAlarms() async => await _android?.canScheduleExactNotifications() ?? true;
  static Future<void> askExactAlarms() async => _android?.requestExactAlarmsPermission();

  /// "Test alarms" in Setup: a real reminder with its buttons, one minute from now.
  static Future<void> test(DateTime at, BrandVariant logo) => notifications.zonedSchedule(
      id: 2, title: 'Ironing', body: 'This is a test reminder. Press Done.', payload: 'iron:test', scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: details(Message(2, at, '', '', ironing: 'test', logo: logo)), androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle);

  @override
  Future<void> wakeAt(DateTime time) => AndroidAlarmManager.oneShotAt(time, _alarmId, onAlarm, exact: true, wakeup: true, allowWhileIdle: true, rescheduleOnReboot: true);

  @override
  Future<void> syncSoon() => Workmanager().registerOneOffTask('sync', 'sync',
      constraints: Constraints(networkType: NetworkType.connected), existingWorkPolicy: ExistingWorkPolicy.replace,
      backoffPolicy: BackoffPolicy.linear, backoffPolicyDelay: const Duration(minutes: 5));

  @override
  Future<void> showDays(Map<String, DayText> days, {required bool icon}) async {
    try {
      await NextfitBrand.show(icon: icon, days: {for (final e in days.entries) e.key: (e.value.logo.name, e.value.day, e.value.evening)});
    } on PlatformException catch (e) {
      debugPrint('icon and widget: $e'); // looks only: reminders and plans go on
    }
  }

  static Future<void> startBackground() async {
    await AndroidAlarmManager.initialize();
    await Workmanager().initialize(onWork);
    // Catches up after a missed alarm, an app update or a change of time zone.
    await Workmanager().registerPeriodicTask('tick', 'tick', frequency: const Duration(hours: 3), existingWorkPolicy: ExistingPeriodicWorkPolicy.keep);
  }
}

Future<App> _background() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await AndroidPhone.init();
  return App.open();
}

/// Sunday 3 AM.
@pragma('vm:entry-point')
Future<void> onAlarm() async {
  final app = await _background();
  await app.core.tick();
  await app.core.phone.syncSoon();
  await app.core.db.close();
}

@pragma('vm:entry-point')
void onWork() => Workmanager().executeTask((task, _) async {
      final app = await _background();
      try {
        if (task == 'tick') {
          await app.core.tick();
          await app.core.phone.syncSoon(); // also backs up what changed while there was no connection
          try {
            await (await app.updater())?.notifyIfNew(notifyUpdate);
          } on Exception catch (e) {
            debugPrint('update check: $e'); // tried again at the next tick
          }
          return true;
        }
        final sync = await app.sync();
        return sync == null || await sync.run(); // false = try again later: a picture is still being drawn
      } on Offline {
        return false;
      } on ServerError catch (e) {
        await app.core.db.write('serverProblem', e.message);
        return e.status == 401 || e.status == 422; // trying again would not help
      } finally {
        await app.core.db.close();
      }
    });

/// Done or Remind later on a reminder, also when the app is closed.
@pragma('vm:entry-point')
Future<void> onButton(NotificationResponse r) async {
  if (r.actionId != _done || !(r.payload ?? '').startsWith('iron:')) return; // later and swiping away: the next hour's reminder is already set
  final app = await _background();
  await app.core.ironed(r.payload!.substring(5));
  await app.core.db.close();
}
