import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:nextfit/services/ports.dart';
import 'package:nextfit/services/update.dart';

import 'fakes.dart';

void main() {
  late World w;
  late FakeInstaller phone;
  late Updater u;
  final apk = utf8.encode('PK a new NextFit'), wrong = utf8.encode('PK something else');
  AppRelease release(int build, [List<int>? bytes]) => AppRelease('1.6.$build', build, sha256.convert(bytes ?? apk).toString(), (bytes ?? apk).length, 'Better guesses.');

  setUp(() {
    w = World(DateTime(2027, 1, 4, 9));
    phone = FakeInstaller(10);
    u = Updater(w.server, w.db, w.files, phone, clock: () => w.time);
  });
  tearDown(() => w.db.close());

  test('a newer build is offered, the same or an older one is not', () async {
    expect(await u.check(), isNull, reason: 'nothing published');
    w.server.release = release(10);
    expect(await u.check(), isNull);
    w.server.release = release(11);
    expect((await u.check())!.version, '1.6.11');
    expect(Updater.ready(await w.db.read('updateReady'))!.build, 11);
    phone.build = 11; // installed
    expect(await u.check(), isNull);
    expect(await w.db.read('updateReady'), isNull);
  });

  test('one notification per new version, however often the phone checks', () async {
    final shown = <int>[];
    w.server.release = release(11);
    for (var i = 0; i < 3; i++) {
      await u.notifyIfNew((r) async => shown.add(r.build));
    }
    w.server.release = release(12);
    await u.notifyIfNew((r) async => shown.add(r.build));
    expect(shown, [11, 12]);
  });

  test('opening the app asks the server at most every six hours', () async {
    w.server.release = release(11);
    expect(await u.checkIfDue(), isNotNull);
    w.server.off = true; // would throw if it asked again
    w.time = w.time.add(const Duration(hours: 5));
    expect((await u.checkIfDue())!.build, 11);
    w.time = w.time.add(const Duration(hours: 2));
    expect(u.checkIfDue(), throwsA(isA<Offline>()));
  });

  test('right after the update the notice goes, without waiting for the next check', () async {
    w.server.release = release(11);
    w.server.apk = apk;
    await u.install((await u.checkIfDue())!, (_) {});
    phone.build = 11; // Android installed it and started the app again
    w.server.off = true; // not asked: the last check is only minutes old
    expect(await u.checkIfDue(), isNull);
    expect(await w.db.read('updateReady'), isNull);
    expect(Directory('${w.files.path}/update').existsSync(), isFalse);
  });

  test('installs only a download whose checksum matches, and downloads it once', () async {
    w.server.release = release(11);
    w.server.apk = apk;
    final shares = <double>[];
    await u.install(w.server.release!, shares.add);
    expect(phone.installed.single, endsWith('nextfit-11.apk'));
    expect(File(phone.installed.single).readAsBytesSync(), apk);
    expect(shares.last, 1);
    await u.install(w.server.release!, shares.add);
    expect(w.server.downloads, 1, reason: 'the file is kept until the update is installed');

    w.server.release = release(12);
    w.server.apk = wrong;
    expect(u.install(w.server.release!, (_) {}), throwsA(isA<FormatException>()));
    await pumpEventQueue();
    expect(phone.installed.length, 2);
    expect(Directory('${w.files.path}/update').listSync().map((f) => f.path.split('/').last), isNot(contains('nextfit-12.apk.part')));

    phone.build = 12;
    await u.check();
    expect(Directory('${w.files.path}/update').existsSync(), isFalse, reason: 'removed once installed');
  });

  test('asks for the install permission first', () async {
    phone.allow = false;
    w.server.release = release(11);
    w.server.apk = apk;
    expect(u.install(w.server.release!, (_) {}), throwsA(isA<NeedsPermission>()));
    await pumpEventQueue();
    expect(w.server.downloads, 0);
    await phone.askToAllow();
    await u.install(w.server.release!, (_) {});
    expect(phone.installed, hasLength(1));
  });
}
