import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:nextfit/data/db.dart';
import 'package:nextfit/engine/models.dart';
import 'package:nextfit/services/http_server.dart';
import 'package:nextfit/services/ports.dart';
import 'package:nextfit/services/sync.dart';

import 'fakes.dart';

/// The app's network code against a real NextFit server with an empty data folder:
///   NEXTFIT_TEST_SERVER=http://127.0.0.1:8767 NEXTFIT_TEST_TOKEN=... NEXTFIT_TEST_PHOTOS=folder flutter test test/app/real_server_test.dart
void main() {
  final address = Platform.environment['NEXTFIT_TEST_SERVER'], photos = Platform.environment['NEXTFIT_TEST_PHOTOS'];

  test('add, correct, send, back up and restore through the real server', () async {
    final server = HttpServerApi(address!, Platform.environment['NEXTFIT_TEST_TOKEN']!);
    final w = World(DateTime(2026, 12, 27, 12));
    addTearDown(w.close);
    await w.core.firstStart();
    final sync = Sync(w.core, server, w.files);

    await expectLater(HttpServerApi(address, 'wrong').health(), throwsA(isA<ServerError>().having((e) => e.message, 'message', 'The token is wrong.')));
    await expectLater(HttpServerApi('http://127.0.0.1:9', 'x').health(), throwsA(isA<Offline>()));
    expect((await server.health())['warnings'], contains('The render worker is not running.'));

    // Added with the server's help.
    final photo = File('$photos/t02.png').copySync('${w.files.path}/shirt.png');
    final (answer, cutout) = await sync.look('shirt-real', photo);
    expect(answer['detected']['type'], 'shirt');
    if (File('$photos/b11.jpg').existsSync()) {
      // Someone wearing jeans and a shirt: the kind decides what is cut out.
      final worn = File('$photos/b11.jpg');
      final (asTop, _) = await sync.look('worn-item', worn, 'top');
      final (asPants, _) = await sync.look('worn-item', worn, 'bottom');
      expect(asTop['detected']['colour_name'], isNot(asPants['detected']['colour_name']));
      expect(asPants['description'], contains('jeans'));
      await server.deleteItem('worn-item');
    }
    expect(File(cutout).lengthSync(), greaterThan(1000));
    await w.core.saveItem(ItemsCompanion.insert(id: 'shirt-real', categoryId: 'shirt', name: 'Real shirt', photoPath: photo.path, tone: 'light', toneOverridden: const Value(true),
        description: Value(answer['description']), canLayer: const Value(true), upload: const Value(Upload.details)));
    // Added while it was off, with a file that is not a photo.
    final bad = File('${w.files.path}/bad.jpg')..writeAsStringSync('this is not a photo');
    await w.core.saveItem(ItemsCompanion.insert(id: 'bad-item', categoryId: 'tshirt', name: 'Bad', photoPath: bad.path, tone: Tone.dark.name));
    expect(await sync.run(), true);
    expect(await w.db.read('serverProblem'), contains('not a photo I can read'));
    await w.core.removeItem('bad-item');
    expect(await sync.run(), true);
    expect(await w.db.read('serverProblem'), null);

    await expectLater(server.render([const RenderRequest('2026-12-28', 'shirt-real', 'nope-1', 'nope-2', null, null)]), throwsA(isA<ServerError>().having((e) => e.status, 'status', 409)));
    await sync.backupNow();

    final n = World(w.time);
    addTearDown(n.close);
    await n.core.firstStart();
    expect(await Sync(n.core, server, n.files).restore(), 1);
    final i = await n.db.select(n.db.items).getSingle();
    expect((i.name, i.tone, i.canLayer, i.categoryId), ('Real shirt', 'light', true, 'shirt'));
    expect(File(i.photoPath).readAsBytesSync(), photo.readAsBytesSync());
    await server.deleteItem('shirt-real');
    expect(await server.items(), isEmpty);
  }, skip: address == null ? 'needs NEXTFIT_TEST_SERVER' : false, timeout: const Timeout(Duration(minutes: 5)));
}
