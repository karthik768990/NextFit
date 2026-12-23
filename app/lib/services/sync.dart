import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha1;
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../data/db.dart';
import '../engine/models.dart';
import '../engine/rules.dart';
import 'core.dart';
import 'ports.dart';

/// Moves photos, renders and backups between phone and server. Every step can be repeated safely.
class Sync {
  Sync(this.core, this.server, this.files);
  final Core core;
  final Server server;
  final Directory files;
  AppDb get db => core.db;
  static bool _running = false;
  String? _problem;

  File _file(String folder, String name) => File(p.join(files.path, folder, name))..parent.createSync(recursive: true);

  /// Files are written completely or not at all.
  Future<String> _save(String folder, String name, Uint8List data) async {
    final f = _file(folder, name), tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(data, flush: true);
    await tmp.rename(f.path);
    return f.path;
  }

  /// Returns true when nothing is left to do. Throws [Offline] when the server cannot be reached.
  Future<bool> run() async {
    if (_running) return false;
    _running = true;
    _problem = null;
    try {
      final int open;
      try {
        await _deletions();
        await _uploads();
        if (await db.read('pictureVersion') != '$pictureVersion') {
          await drawAgain(); // the server draws better now: this week's pictures once more
          await db.write('pictureVersion', '$pictureVersion');
        }
        await _submit();
        open = await _collect();
        await _tidy();
      } on ServerError {
        await _backupIfDue(); // a problem with a photo or a picture must not hold up the backup
        rethrow;
      }
      await _backupIfDue();
      if (await db.read('serverProblem') != _problem) await db.write('serverProblem', _problem);
      return open == 0;
    } finally {
      _running = false;
    }
  }

  // ------------------------------------------------------------ wardrobe
  Future<void> _deletions() async {
    for (final i in await (db.select(db.items)..where((t) => t.removed.equals(true) & t.upload.equals(Upload.done.index).not())).get()) {
      await server.deleteItem(i.id);
      await _item(i.id, const ItemsCompanion(upload: Value(Upload.done)));
    }
  }

  Future<void> _item(String id, ItemsCompanion c) => (db.update(db.items)..where((t) => t.id.equals(id))).write(c);

  Map<String, dynamic> details(ItemRow i) => {
        'name': i.name, 'categoryId': i.categoryId, 'lab': [i.labL, i.labA, i.labB], 'tone': i.tone, 'toneOverridden': i.toneOverridden,
        'typeGuess': i.typeGuess, 'canLayer': i.canLayer, 'needsIroning': i.needsIroning, 'fit': i.fit,
      };

  Future<void> _uploads() async {
    final cats = await core.categories();
    for (final i in await (db.select(db.items)..where((t) => t.removed.equals(false) & t.upload.equals(Upload.done.index).not())).get()) {
      var row = i;
      try {
        if (i.upload == Upload.photo) {
          // Added while the server was off: fill in what only the server can see, but keep every correction.
          await _apply(i.id, await server.ingest(i.id, await File(i.photoPath).readAsBytes(), p.basename(i.photoPath), cats[i.categoryId]!.slot.name));
          row = await (db.select(db.items)..where((t) => t.id.equals(i.id))).getSingle();
        }
        await server.saveItem(row.id, {'slot': cats[row.categoryId]!.slot.name, 'description': row.description, 'active': row.active, 'details': details(row)});
        await _item(row.id, const ItemsCompanion(upload: Value(Upload.done)));
      } on ServerError catch (e) {
        if (e.status != 413 && e.status != 422) rethrow;
        _problem = '${i.name}: ${e.message}. Take a new photo of it.'.replaceFirst('..', '.'); // one bad photo must not hold up the rest
      }
    }
  }

  Future<void> _apply(String id, Map<String, dynamic> answer) async {
    final i = await (db.select(db.items)..where((t) => t.id.equals(id))).getSingle(), d = answer['detected'] as Map<String, dynamic>;
    final lab = [for (final x in d['colour_lab'] as List) (x as num).toDouble()];
    await _item(id, ItemsCompanion(
        labL: Value(lab[0]), labA: Value(lab[1]), labB: Value(lab[2]), typeGuess: Value(d['type']), upload: const Value(Upload.details),
        tone: i.toneOverridden ? const Value.absent() : Value(d['tone']), description: i.description.isEmpty ? Value(answer['description']) : const Value.absent(),
        cutoutPath: Value(await _save('cutouts', '$id.webp', await server.itemImage(id, 'cutout')))));
  }

  /// Used by the "add item" screen: what the server sees in this photo, and the cut-out picture.
  Future<(Map<String, dynamic>, String)> look(String id, File photo, [String? slot]) async {
    final answer = await server.ingest(id, await photo.readAsBytes(), p.basename(photo.path), slot);
    return (answer, await _save('cutouts', '$id.webp', await server.itemImage(id, 'cutout')));
  }

  // ------------------------------------------------------------ renders
  Future<List<OutfitRow>> _wanted(Set<String> notReady) async => [
        for (final o in await (db.select(db.outfits)
              ..where((o) => o.date.isBiggerOrEqualValue(dayKey(core.now())) & o.status.equals('planned') & o.renderStatus.equals('none'))
              ..orderBy([(o) => OrderingTerm(expression: o.date)]))
            .get())
          if (![o.topId, o.bottomId, o.footwearId, o.layerId].any(notReady.contains)) o,
      ];

  Future<void> _outfit(int id, OutfitsCompanion c) => (db.update(db.outfits)..where((t) => t.id.equals(id))).write(c);

  Future<void> _submit() async {
    final notReady = {for (final i in await (db.select(db.items)..where((t) => t.upload.equals(Upload.done.index).not())).get()) i.id};
    final want = await _wanted(notReady);
    if (want.isEmpty || await db.read('bodyUploaded') != 'yes') return;
    // The watch goes on the picture once its photo is on the server; until then the outfit is drawn without it.
    final all = {for (final i in await core.items()) i.id: i};
    String? watch(OutfitRow o) => switch (Core.lookOf(o, all)) {
          final look? => watchFor(look, all.values.where((i) => !notReady.contains(i.id)))?.id,
          null => null,
        };
    try {
      final jobs = await server.render([for (final o in want) RenderRequest(o.date, o.topId, o.bottomId, o.footwearId, o.layerId, o.jobId, watchId: watch(o))]);
      for (final (n, j) in jobs.indexed) {
        await _outfit(want[n].id, OutfitsCompanion(jobId: Value(j.id), renderStatus: const Value('waiting'), renderNote: Value(j.note)));
      }
    } on ServerError catch (e) {
      if (e.missing.isEmpty) rethrow;
      for (final id in e.missing) {
        await _item(id, const ItemsCompanion(upload: Value(Upload.photo)));
      }
      await _uploads();
      rethrow; // the next run submits again
    }
  }

  Future<int> _collect() async {
    var open = 0;
    for (final o in await (db.select(db.outfits)..where((o) => o.renderStatus.equals('waiting') & o.status.isIn(['planned', 'worn', 'notWorn']))).get()) {
      final JobInfo j;
      try {
        j = await server.job(o.jobId!);
      } on ServerError catch (e) {
        if (e.status != 404) rethrow;
        await _outfit(o.id, const OutfitsCompanion(renderStatus: Value('none'), jobId: Value(null)));
        open++;
        continue;
      }
      switch (j.status) {
        case 'done':
          await _download(o);
        case 'failed':
          await _outfit(o.id, OutfitsCompanion(renderStatus: const Value('failed'), renderNote: Value(j.note)));
        case 'cancelled':
          await _outfit(o.id, const OutfitsCompanion(renderStatus: Value('none'), jobId: Value(null)));
          open++;
        default:
          open++;
          if (j.note != o.renderNote) await _outfit(o.id, OutfitsCompanion(renderNote: Value(j.note)));
      }
    }
    return open;
  }

  Future<void> _download(OutfitRow o) async {
    final name = '${o.date}_${o.id}_${o.jobId!.length > 8 ? o.jobId!.substring(0, 8) : o.jobId}'; // a new name for a new picture, so no screen shows the old one from its cache
    final image = await _save('renders', '$name.webp', await server.picture(o.jobId!, 'phone'));
    final thumb = await _save('thumbs', '$name.webp', await server.picture(o.jobId!, 'thumb'));
    await _outfit(o.id, OutfitsCompanion(renderStatus: const Value('done'), renderNote: const Value(''), renderPath: Value(image), thumbPath: Value(thumb)));
    for (final old in [o.renderPath, o.thumbPath]) {
      if (old != null && old != image && old != thumb && File(old).existsSync()) File(old).deleteSync();
    }
  }

  /// Raised when the server draws noticeably better (1.6.3: rolled sleeves and the watch; 1.6.4: better rolled sleeves; 1.6.5: the watch drawn on a wrist close-up; 1.7.0: the watch from its own photo, trouser fits, the logo-free body photo), so the coming days are drawn again once.
  static const pictureVersion = 5;

  /// The coming days of this week are drawn again with what the server can do now. The old pictures stay until the new ones are there.
  Future<void> drawAgain() async {
    await (db.update(db.outfits)
          ..where((o) => o.date.isBiggerOrEqualValue(dayKey(core.now())) & o.status.equals('planned') & o.renderStatus.isIn(['done', 'failed'])))
        .write(const OutfitsCompanion(renderStatus: Value('none'), renderNote: Value(''), jobId: Value(null)));
  }

  /// Fetches a picture again that was removed from the phone to save space.
  Future<void> again(OutfitRow o) => _download(o);

  Future<void> tryAgain(OutfitRow o) async {
    await _outfit(o.id, const OutfitsCompanion(renderStatus: Value('none'), renderNote: Value(''), jobId: Value(null)));
    await core.phone.syncSoon();
  }

  /// The phone keeps this week and the two before it. History keeps the thumbnails.
  Future<void> _tidy() async {
    final limit = dayKey(mondayOf(core.now()).subtract(const Duration(days: 14)));
    for (final o in await (db.select(db.outfits)..where((o) => o.renderPath.isNotNull() & (o.date.isSmallerThanValue(limit) | o.status.isIn(['flagged', 'moved'])))).get()) {
      final f = File(o.renderPath!);
      if (f.existsSync()) f.deleteSync();
      await _outfit(o.id, const OutfitsCompanion(renderPath: Value(null)));
    }
  }

  // ------------------------------------------------------------ body photo
  Future<void> uploadBody(File photo) async {
    await server.uploadBody(await photo.readAsBytes(), p.basename(photo.path));
    await db.write('bodyUploaded', 'yes');
    await (db.update(db.outfits)..where((o) => o.date.isBiggerOrEqualValue(dayKey(core.now())) & o.status.equals('planned')))
        .write(const OutfitsCompanion(renderStatus: Value('none'), jobId: Value(null)));
    await core.phone.syncSoon();
  }

  // ------------------------------------------------------------ backup
  static const _settings = ['anchorMonday', 'darkTarget', 'quietFrom', 'quietTo', 'setupDone', 'setupSeen', 'bodyUploaded', 'lookOnce', 'iconFollowsDay'];

  Future<Map<String, dynamic>> backup() async => {
        'version': 1,
        'savedAt': core.now().toIso8601String(),
        'taste': jsonDecode(await db.read('taste') ?? '{}'),
        'settings': {for (final k in _settings) k: ?await db.read(k)},
        'categories': [for (final c in await db.select(db.categories).get()) c.toJson()],
        'weeks': [for (final w in await db.select(db.weekPlans).get()) w.toJson()],
        'outfits': [for (final o in await db.select(db.outfits).get()) o.toJson()],
        'reserved': [for (final r in await db.select(db.reserved).get()) r.toJson()],
        'ironing': [for (final t in await db.select(db.ironingTasks).get()) t.toJson()],
        'pairs': [for (final x in await db.select(db.pairRatings).get()) x.toJson()],
      };

  Future<void> backupNow() async {
    final b = await backup();
    await server.putBackup(b);
    await db.write('backupMark', _mark(b));
    await db.write('lastBackup', core.now().toIso8601String());
  }

  /// Tells whether anything worth keeping is different. The time and the paths on this phone do not count.
  static String _mark(Map<String, dynamic> b) => sha1.convert(utf8.encode(jsonEncode({
        ...b, 'savedAt': null,
        'outfits': [for (final o in b['outfits'] as List) {...o as Map<String, dynamic>, 'renderNote': null, 'renderPath': null, 'thumbPath': null}],
      }))).toString();

  /// True when something changed since the last backup. Before the first plan there is nothing to keep, and a new
  /// phone must not put an empty backup over the one that is about to be restored.
  Future<bool> backupDue() async => await db.read('setupDone') == 'yes' && await db.read('backupMark') != _mark(await backup());

  Future<void> _backupIfDue() async {
    if (await backupDue()) await backupNow();
  }

  /// A new phone: wardrobe, taste, settings and history come back from the server.
  Future<int> restore() async {
    final remote = await server.items(), b = await server.getBackup();
    final photos = <String, (String, String)>{};
    for (final i in remote) {
      final id = i['id'] as String;
      photos[id] = (await _save('photos', '$id.jpg', await server.itemImage(id, 'photo')), await _save('cutouts', '$id.webp', await server.itemImage(id, 'cutout')));
    }
    await db.transaction(() async {
      for (final i in remote) {
        final d = i['details'] as Map<String, dynamic>, lab = d['lab'] as List? ?? [50, 0, 0], id = i['id'] as String;
        await db.into(db.items).insertOnConflictUpdate(ItemsCompanion.insert(
            id: id, categoryId: d['categoryId'] ?? 'shirt', name: d['name'] ?? i['description'], photoPath: photos[id]!.$1, cutoutPath: Value(photos[id]!.$2),
            labL: Value((lab[0] as num).toDouble()), labA: Value((lab[1] as num).toDouble()), labB: Value((lab[2] as num).toDouble()),
            tone: d['tone'] ?? 'medium', toneOverridden: Value(d['toneOverridden'] ?? false), typeGuess: Value(d['typeGuess']), description: Value(i['description']),
            canLayer: Value(d['canLayer'] ?? false), needsIroning: Value(d['needsIroning'] ?? false), active: Value(i['active']), upload: const Value(Upload.done),
            fit: Value(fits.contains(d['fit']) ? d['fit'] as String : 'regular')));
      }
      if (b == null) return;
      for (final c in b['categories'] as List? ?? []) {
        await db.into(db.categories).insertOnConflictUpdate(CategoryRow.fromJson(c));
      }
      for (final w in b['weeks'] as List? ?? []) {
        await db.into(db.weekPlans).insertOnConflictUpdate(WeekRow.fromJson(w));
      }
      for (final o in b['outfits'] as List? ?? []) {
        final row = OutfitRow.fromJson(o);
        // Pictures are fetched again: the paths belong to the old phone.
        final fetch = row.jobId != null && row.renderStatus == 'done' ? 'waiting' : row.renderStatus;
        await db.into(db.outfits).insertOnConflictUpdate(row.copyWith(renderPath: const Value(null), thumbPath: const Value(null), renderStatus: fetch));
      }
      for (final r in b['reserved'] as List? ?? []) {
        await db.into(db.reserved).insertOnConflictUpdate(ReservedRow.fromJson(r));
      }
      for (final t in b['ironing'] as List? ?? []) {
        await db.into(db.ironingTasks).insertOnConflictUpdate(IroningRow.fromJson(t));
      }
      for (final x in b['pairs'] as List? ?? []) {
        await db.into(db.pairRatings).insertOnConflictUpdate(PairRow.fromJson(x));
      }
      await db.write('taste', jsonEncode(b['taste']));
      for (final e in (b['settings'] as Map).entries) {
        await db.write(e.key, e.value as String);
      }
    });
    await core.changed();
    return remote.length;
  }
}
