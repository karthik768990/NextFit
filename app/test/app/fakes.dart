import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:nextfit/data/db.dart';
import 'package:nextfit/engine/models.dart';
import 'package:nextfit/services/core.dart';
import 'package:nextfit/services/ports.dart';
import 'package:nextfit/services/update.dart';
import 'package:nextfit/services/sync.dart';

/// Stands in for Android: keeps what was scheduled and shows it when the test clock gets there.
class FakePhone implements Phone {
  List<Message> scheduled = [];
  DateTime? wake;
  int syncs = 0;
  @override
  Future<void> schedule(List<Message> m) async => scheduled = [...m]..sort((a, b) => a.at.compareTo(b.at));
  @override
  Future<void> wakeAt(DateTime t) async => wake = t;
  @override
  Future<void> syncSoon() async => syncs++;
  Map<String, DayText> days = {};
  bool icon = false;
  @override
  Future<void> showDays(Map<String, DayText> days, {required bool icon}) async {
    this.days = days;
    this.icon = icon;
  }
}

class FakeServer implements Server {
  bool off = false, drawing = false;
  final stored = <String, Map<String, dynamic>>{}, photos = <String, Uint8List>{}, jobs = <String, RenderRequest>{};
  Map<String, dynamic>? saved;
  int uploads = 0;
  void _up() {
    if (off) throw Offline();
  }

  @override
  Future<Map<String, dynamic>> health() async => {'gpu': null, 'warnings': [], 'can_pause_others': true, 'disk_free_gb': 90};
  @override
  Future<Map<String, dynamic>> ingest(String id, Uint8List photo, String fileName, String? slot) async {
    _up();
    if (String.fromCharCodes(photo) == 'bad') throw ServerError(422, 'This file is not a photo I can read');
    uploads++;
    photos[id] = photo;
    return {'description': 'a navy t-shirt', 'detected': {'type': 'tshirt', 'colour_lab': [20, 2, -10], 'tone': 'dark', 'colour_name': 'navy'}};
  }

  @override
  Future<void> saveItem(String id, Map<String, dynamic> body) async {
    _up();
    if (!photos.containsKey(id)) throw ServerError(404, 'Send the photo first');
    stored[id] = {'id': id, ...body};
  }

  @override
  Future<void> deleteItem(String id) async {
    _up();
    stored.remove(id);
    photos.remove(id);
  }

  @override
  Future<List<Map<String, dynamic>>> items() async => stored.values.toList();
  @override
  Future<Uint8List> itemImage(String id, String which) async => photos[id]!;
  @override
  Future<void> uploadBody(Uint8List photo, String fileName) async => _up();
  @override
  Future<List<JobInfo>> render(List<RenderRequest> outfits) async {
    _up();
    final missing = {for (final o in outfits) for (final i in [o.topId, o.bottomId, o.footwearId, ?o.layerId]) if (!photos.containsKey(i)) i};
    if (missing.isNotEmpty) throw ServerError(409, 'The server does not have these items yet', missing: [...missing]);
    return [for (final o in outfits) JobInfo(() {
          final id = 'job${jobs.length}';
          jobs[id] = o;
          return id;
        }(), 'queued', '')];
  }

  @override
  Future<JobInfo> job(String id) async {
    _up();
    return JobInfo(id, drawing ? 'running' : 'done', '');
  }

  @override
  Future<Uint8List> picture(String jobId, String size) async => Uint8List.fromList([1, 2, 3]);
  @override
  Future<void> putBackup(Map<String, dynamic> body) async {
    _up();
    saved = body;
  }

  @override
  Future<Map<String, dynamic>?> getBackup() async => saved;

  /// What publish_app.py would have put on the server, and the bytes the download delivers.
  AppRelease? release;
  List<int> apk = const [];
  int downloads = 0;
  @override
  Future<AppRelease?> latestApp() async {
    _up();
    return release;
  }

  @override
  Future<void> downloadApp(File to, void Function(int received) progress) async {
    _up();
    downloads++;
    await to.writeAsBytes(apk);
    progress(apk.length);
  }
}

class FakeInstaller implements Installer {
  FakeInstaller(this.build, {this.allow = true});
  int build;
  bool allow;
  final installed = <String>[];
  @override
  Future<(String, int)> version() async => ('1.6.$build', build);
  @override
  Future<bool> allowed() async => allow;
  @override
  Future<void> askToAllow() async => allow = true;
  @override
  Future<void> install(String path) async => installed.add(path);
}

/// A phone with a clock that the test moves. Everything that would wake the app does so here as well.
class World {
  World(this.time, {FakeServer? server}) : server = server ?? FakeServer() {
    core = Core(db, phone, clock: () => time);
    sync = Sync(core, this.server, files);
  }
  DateTime time;
  final FakeServer server;
  final db = AppDb(NativeDatabase.memory());
  final phone = FakePhone();
  final files = Directory.systemTemp.createTempSync('nextfit');
  late final Core core;
  late final Sync sync;
  final shown = <Message>[];

  Future<void> close() async {
    await db.close();
    files.deleteSync(recursive: true);
  }

  Future<void> add(String id, String cat, Tone tone, {bool layer = false, String colour = ''}) async {
    final c = defaultCategories.firstWhere((x) => x.id == cat), f = File('${files.path}/$id.jpg')..writeAsBytesSync(id.codeUnits);
    await core.saveItem(ItemsCompanion.insert(id: id, categoryId: cat, name: id, photoPath: f.path, tone: tone.name, toneOverridden: const Value(true), needsIroning: Value(c.needsIroning), canLayer: Value(layer),
        labL: Value({Tone.dark: 20.0, Tone.medium: 50.0, Tone.light: 85.0}[tone]!), description: Value(colour.isEmpty ? '' : 'a $colour $cat')));
  }

  /// Six tops, seven pants and shoes: enough for a week and one layered day.
  Future<void> wardrobe({bool secondWhite = false}) async {
    await core.firstStart();
    // Every top and every pair of pants in its own shade, so the shade rule never decides a test about something else.
    for (var i = 0; i < 4; i++) {
      await add('shirt$i', 'shirt', i == 3 ? Tone.light : Tone.dark, layer: true, colour: ['navy', 'green', 'red', 'white'][i]);
      await add('tee$i', 'tshirt', i == 0 ? Tone.light : Tone.dark, colour: ['yellow', 'black', 'blue', 'purple'][i]);
      await add('jean$i', i.isEven ? 'jeans' : 'cargo', i < 2 ? Tone.dark : Tone.light, colour: ['black', 'blue', 'grey', 'beige'][i]);
      await add('chino$i', 'cotton_pants', i < 2 ? Tone.dark : Tone.light, colour: ['brown', 'navy', 'green', 'white'][i]);
    }
    await add('white', 'sneaker', Tone.light);
    await add('black', 'sneaker', Tone.dark);
    await add('slipper', 'slipper', Tone.dark);
    // With one light pair, a day between two days in it has no shoes for dark pants.
    if (secondWhite) await add('white2', 'sneaker', Tone.light);
  }

  /// Moves the clock and shows, wakes and ticks in the right order. [onShow] plays the person.
  Future<void> until(DateTime end, {Future<void> Function(Message)? onShow, bool alarms = true}) async {
    var tick = time.add(const Duration(hours: 3));
    while (true) {
      final m = phone.scheduled.where((m) => m.at.isAfter(time)).firstOrNull?.at;
      final next = [end, ?m, if (alarms) ?phone.wake, tick].reduce((a, b) => a.isBefore(b) ? a : b);
      final due = phone.scheduled.where((x) => x.at == next).toList();
      time = next.isAfter(time) ? next : time;
      for (final x in due) {
        shown.add(x);
        await onShow?.call(x);
      }
      if (alarms && phone.wake != null && !phone.wake!.isAfter(time)) await core.tick();
      if (!tick.isAfter(time)) {
        await core.tick();
        tick = tick.add(const Duration(hours: 3));
      }
      if (!time.isBefore(end)) return;
    }
  }
}
