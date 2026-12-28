import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:nextfit/data/db.dart' show ItemsCompanion;
import 'package:nextfit/engine/models.dart';
import 'package:nextfit/engine/planner.dart';
import 'package:nextfit/engine/rules.dart';
import 'package:nextfit/services/core.dart';
import 'package:nextfit/services/ports.dart';

import 'fakes.dart';

// Sunday 27 December 2026, 1 AM.
DateTime at(int d, int h, [int m = 0]) => DateTime(2026, 12, d, h, m);

Future<World> ready({DateTime? time, bool secondWhite = false}) async {
  final w = World(time ?? at(27, 1));
  addTearDown(w.close);
  await w.wardrobe(secondWhite: secondWhite);
  await w.db.write('setupDone', 'yes');
  await w.core.refresh();
  return w;
}

Future<void> checkRules(World w, DateTime monday) async {
  final all = {for (final i in await w.core.items()) i.id: i}, used = <String>{}, anchor = await w.core.anchor();
  final week = await w.core.weekOutfits(monday);
  expect(week.length, 6);
  for (final o in week) {
    final look = Core.lookOf(o, all)!, genre = genreOf(parseDay(o.date), anchor)!;
    expect(o.genre, genre.name);
    expect(brokenRule(look, genre, used: used, layered: look.layer != null), null, reason: o.date);
    used.addAll(look.limitedIds);
  }
}

void main() {
  test('a whole week by itself: planning, evening texts, ironing every hour outside the quiet hours', () async {
    final w = await ready();
    await w.until(at(27, 2, 59));
    expect(await w.core.weekOutfits(DateTime.utc(2026, 12, 28)), isEmpty);
    await w.until(at(27, 3));
    await checkRules(w, DateTime.utc(2026, 12, 28));
    await w.until(DateTime(2027, 1, 3, 2));

    final texts = w.shown.where((m) => m.ironing == null).toList();
    expect([for (final m in texts) (m.at.weekday, m.at.hour)], [for (final d in [7, 1, 2, 3, 4, 5, 6]) (d, 19)]);
    expect(texts.last.title, 'Tomorrow is your day off');
    expect(texts.take(6).every((m) => m.title.startsWith('Tomorrow · ')), true);

    // Every day that needs ironing: one reminder an hour, 8 PM to 6 PM, never from 2 to 6.
    for (final t in await w.db.select(w.db.ironingTasks).get()) {
      final hours = [for (final m in w.shown) if (m.ironing == t.outfitDate) m.at.hour];
      expect(hours, [20, 21, 22, 23, 0, 1, for (var h = 6; h < 19; h++) h], reason: t.outfitDate);
    }
    expect(w.shown.where((m) => m.ironing != null).every((m) => m.gone!.inMinutes < 60), true);
    final past = await w.db.select(w.db.outfits).get();
    expect(past.every((o) => o.status == 'worn'), true);
  });

  test('Done stops the reminders for that day only', () async {
    final w = await ready();
    var n = 0;
    await w.until(at(31, 19), onShow: (m) async {
      if (m.ironing == '2026-12-29' && ++n == 3) await w.core.ironed('2026-12-29');
    });
    expect(w.shown.where((m) => m.ironing == '2026-12-29').length, 3);
    expect(w.shown.where((m) => m.ironing == '2026-12-31').length, 19);
  });

  test('a phone that was off at 3 AM on Sunday plans as soon as it is on again', () async {
    final w = await ready();
    w.time = at(27, 18);
    await w.core.tick();
    await checkRules(w, DateTime.utc(2026, 12, 28));
    await w.until(at(27, 19));
    expect(w.shown.single.title, startsWith('Tomorrow · '));
  });

  test('Not this one, swap, and layering keep every rule and update the reminders', () async {
    final w = await ready(secondWhite: true);
    await w.until(at(28, 9));
    final monday = DateTime.utc(2026, 12, 28), before = (await w.core.outfitOn('2026-12-30'))!;
    await w.core.flag('2026-12-30');
    final after = (await w.core.outfitOn('2026-12-30'))!;
    expect((after.topId, after.bottomId, after.footwearId) == (before.topId, before.bottomId, before.footwearId), false);
    await checkRules(w, monday);

    final choices = await w.core.swapChoices('2026-12-30', after.footwearId);
    if (choices.isNotEmpty) await w.core.swap('2026-12-30', after.footwearId, choices.first);
    await checkRules(w, monday);

    final first = (await w.core.outfitOn('2026-12-31'))!;
    final to = await w.core.addLayer('2026-12-31');
    final layered = (await w.core.outfitOn('2026-12-31'))!;
    expect(layered.layerId, isNotNull);
    expect(to.isAfter(DateTime.utc(2027, 1, 3)), true);
    expect(await w.core.used(monday), containsAll([first.topId, first.bottomId]));
    await checkRules(w, monday);
    final iron = await (w.db.select(w.db.ironingTasks)..where((t) => t.outfitDate.equals('2026-12-31'))).getSingle();
    expect(iron.itemIds, contains(layered.layerId));

    // Next week starts with the outfit that was moved.
    await w.until(DateTime(2027, 1, 3, 3));
    final moved = (await w.core.outfitOn(dayKey(to)))!;
    expect((moved.topId, moved.bottomId), (first.topId, first.bottomId)); // the shoes may differ: never two days in a row
    await checkRules(w, DateTime.utc(2027, 1, 4));
  });

  test('Plan the week again: new outfits from tomorrow on, today kept, the old picture jobs reused', () async {
    final w = await ready();
    await w.until(at(29, 9)); // Tuesday morning
    await w.db.write('bodyUploaded', 'yes');
    await w.sync.run();
    final monday = DateTime.utc(2026, 12, 28), before = {for (final o in await w.core.weekOutfits(monday)) o.date: o};
    final jobs = w.server.jobs.length;
    expect(await w.core.replanWeek(), 4, reason: 'Wednesday to Saturday');
    final after = {for (final o in await w.core.weekOutfits(monday)) o.date: o};
    expect(after.length, 6);
    String look(o) => [o.topId, o.layerId, o.bottomId, o.footwearId].join('|');
    for (final d in ['2026-12-28', '2026-12-29']) {
      expect(after[d]!.id, before[d]!.id, reason: '$d is past or today and stays');
    }
    final future = ['2026-12-30', '2026-12-31', '2027-01-01', '2027-01-02'];
    expect(future.where((d) => look(after[d]) != look(before[d])), isNotEmpty, reason: 'new outfits');
    for (final d in future) {
      expect(after[d]!.id, isNot(before[d]!.id));
      expect(after[d]!.jobId, before[d]!.jobId, reason: 'the server redraws the old job with the new outfit');
    }
    await checkRules(w, monday);
    await w.sync.run();
    final sent = w.server.jobs.values.skip(jobs).toList();
    expect({for (final r in sent) r.date: r.replaces}, {for (final d in future) d: before[d]!.jobId},
        reason: 'each new picture replaces the old one, which the server cancels if it has not started');
    expect(await w.core.replanWeek(), 4, reason: 'it can be asked again');
    await checkRules(w, monday);
  });

  test('Plan the week again with too few clothes keeps the old plan', () async {
    final w = await ready();
    await w.until(at(29, 9));
    final monday = DateTime.utc(2026, 12, 28), before = [for (final o in await w.core.weekOutfits(monday)) o.id];
    await (w.db.update(w.db.items)..where((i) => i.id.isIn(['jean0', 'jean1']))).write(const ItemsCompanion(active: Value(false)));
    await expectLater(w.core.replanWeek(), throwsA(isA<NoOutfit>()));
    expect([for (final o in await w.core.weekOutfits(monday)) o.id], before);
    expect(await w.db.read('alert'), null, reason: 'the week still has its outfits');
  });

  test('not worn frees the clothes; a removed item leaves the plan', () async {
    final w = await ready();
    await w.until(at(28, 20));
    final o = (await w.core.outfitOn('2026-12-28'))!;
    await w.core.markWorn('2026-12-28', false);
    expect(await w.core.used(DateTime.utc(2026, 12, 28)), isNot(contains(o.topId)));
    final wed = (await w.core.outfitOn('2026-12-30'))!;
    await w.core.removeItem(wed.topId);
    expect((await w.core.outfitOn('2026-12-30'))!.topId, isNot(wed.topId));
    await w.sync.run();
    expect(w.server.stored.containsKey(wed.topId), false);
  });

  test('a wardrobe that is too small gives one clear message and plans nothing', () async {
    final w = await ready();
    for (final i in ['jean0', 'jean1']) {
      await w.core.removeItem(i);
    }
    await w.until(at(27, 12));
    expect(await w.core.weekOutfits(DateTime.utc(2026, 12, 28)), isEmpty);
    final alerts = w.shown.where((m) => m.title == 'I could not plan your week').toList();
    expect(alerts.length, 1);
    expect(alerts.single.body, contains('casual'));
    expect(alerts.single.at.hour, greaterThanOrEqualTo(6));
    await w.add('jean9', 'jeans', Tone.dark);
    await w.core.planWeek();
    expect(await w.db.read('alert'), null);
  });

  test('server off: everything goes on, and the pictures follow later', () async {
    final w = await ready();
    w.server.off = true;
    await w.until(at(27, 3));
    await w.db.write('bodyUploaded', 'yes');
    await expectLater(w.sync.run(), throwsA(isA<Offline>()));
    await checkRules(w, DateTime.utc(2026, 12, 28));
    w.server
      ..off = false
      ..drawing = true;
    expect(await w.sync.run(), false);
    expect(w.server.jobs.length, 6);
    expect(w.server.stored.length, 19);
    w.server.drawing = false;
    expect(await w.sync.run(), true);
    for (final o in await w.core.weekOutfits(DateTime.utc(2026, 12, 28))) {
      expect(File(o.renderPath!).existsSync(), true);
    }
    expect(await w.sync.run(), true);
    expect(w.server.jobs.length, 6, reason: 'nothing is sent twice');
    // Your own corrections win over what the server saw.
    expect((await w.db.select(w.db.items).get()).firstWhere((i) => i.id == 'shirt3').tone, 'light');
  });

  test('after a server update the coming days are drawn again once, with the watch; the old picture stays until then', () async {
    final w = await ready();
    await w.until(at(27, 3));
    await w.db.write('bodyUploaded', 'yes');
    await w.db.write('pictureVersion', '1'); // a phone from before 1.6.3
    await w.sync.run();
    await w.sync.run();
    expect(w.server.jobs.length, 6);
    await w.db.write('pictureVersion', '1');
    await w.add('Silver watch', 'watch', Tone.light);
    await w.add('Black watch', 'watch', Tone.dark);
    final before = {for (final o in await w.core.weekOutfits(DateTime.utc(2026, 12, 28))) o.date: o.renderPath!};
    w.server.drawing = true;
    await w.sync.run();
    expect(w.server.jobs.length, 12, reason: 'every coming day once more');
    expect(w.server.jobs.values.skip(6).every((r) => r.watchId != null), true);
    for (final o in await w.core.weekOutfits(DateTime.utc(2026, 12, 28))) {
      expect(o.renderPath, before[o.date], reason: 'the old picture shows while the new one is drawn');
    }
    w.server.drawing = false;
    await w.sync.run();
    for (final o in await w.core.weekOutfits(DateTime.utc(2026, 12, 28))) {
      expect(o.renderPath, isNot(before[o.date]));
      expect(File(o.renderPath!).existsSync(), true);
      expect(File(before[o.date]!).existsSync(), false, reason: 'the old file is removed');
    }
    await w.sync.run();
    expect(w.server.jobs.length, 12, reason: 'only once');
  });

  test('one unreadable photo does not hold up the other clothes', () async {
    final w = await ready();
    await w.db.write('bodyUploaded', 'yes');
    final o = (await w.until(at(27, 3)).then((_) => w.core.outfitOn('2026-12-29')))!;
    File('${w.files.path}/${o.topId}.jpg').writeAsStringSync('bad');
    expect(await w.sync.run(), true);
    expect(w.server.stored.length, 18);
    expect(w.server.jobs.length, 5);
    expect(await w.db.read('serverProblem'), contains(o.topId));
  });

  test('a server that lost the items gets them again', () async {
    final w = await ready();
    await w.db.write('bodyUploaded', 'yes');
    await w.sync.run();
    await w.until(at(27, 3));
    w.server.photos.clear();
    await expectLater(w.sync.run(), throwsA(isA<ServerError>()));
    expect(await w.sync.run(), true);
    expect(w.server.jobs.length, 6);
  });

  test('restore on a clean install gives back wardrobe, taste, settings, plan and history', () async {
    final w = await ready();
    await w.db.write('bodyUploaded', 'yes');
    await w.db.write('darkTarget', '0.4');
    await w.until(at(29, 9));
    await w.core.thumbs('2026-12-29', true);
    await w.sync.run();
    await w.sync.backupNow();

    final n = World(w.time, server: w.server);
    addTearDown(n.close);
    await n.core.firstStart();
    expect(await n.sync.restore(), 19);
    expect(await n.db.read('taste'), await w.db.read('taste'));
    expect(await n.core.darkTarget(), 0.4);
    expect(await n.core.anchor(), await w.core.anchor());
    final a = await w.db.select(w.db.items).get(), b = {for (final i in await n.db.select(n.db.items).get()) i.id: i};
    for (final i in a) {
      expect((b[i.id]!.name, b[i.id]!.categoryId, b[i.id]!.tone, b[i.id]!.canLayer, b[i.id]!.needsIroning), (i.name, i.categoryId, i.tone, i.canLayer, i.needsIroning));
      expect(File(b[i.id]!.photoPath).readAsBytesSync(), File(i.photoPath).readAsBytesSync());
    }
    expect([for (final m in n.phone.scheduled) (m.id, m.at, m.body)], [for (final m in w.phone.scheduled) if (m.at.isAfter(w.time)) (m.id, m.at, m.body)]);
    expect(await n.sync.run(), true);
    expect(File((await n.core.outfitOn('2026-12-29'))!.renderPath!).existsSync(), true);
  });

  test('changing the first genre plans the remaining days again', () async {
    final w = await ready();
    await w.until(at(29, 9));
    await w.core.startWith(Genre.classic);
    final a = (await w.core.outfitOn('2026-12-30'))!.genre;
    await w.core.startWith(a == 'classic' ? Genre.casual : Genre.classic);
    expect((await w.core.outfitOn('2026-12-30'))!.genre, isNot(a));
  });

  test('a correction plans again only the days it breaks', () async {
    final w = await ready();
    await w.until(at(27, 4));
    final o = (await w.core.outfitOn('2026-12-30'))!, row = await (w.db.select(w.db.items)..where((i) => i.id.equals(o.topId))).getSingle();
    await w.core.saveItem(row.toCompanion(true).copyWith(name: const Value('Favourite')));
    expect((await w.core.outfitOn('2026-12-30'))!.id, o.id);
    await w.core.saveItem(row.toCompanion(true).copyWith(active: const Value(false)));
    expect((await w.core.outfitOn('2026-12-30'))!.topId, isNot(o.topId));
  });

  test('pictures older than three weeks leave the phone, thumbnails stay', () async {
    final w = await ready();
    await w.db.write('bodyUploaded', 'yes');
    await w.until(at(27, 3));
    await w.sync.run();
    final o = (await w.core.outfitOn('2026-12-28'))!;
    w.time = DateTime(2027, 1, 19, 12);
    await w.core.tick();
    await w.sync.run();
    final later = await (w.db.select(w.db.outfits)..where((x) => x.id.equals(o.id))).getSingle();
    expect(later.renderPath, null);
    expect(File(o.renderPath!).existsSync(), false);
    expect(File(later.thumbPath!).existsSync(), true);
  });

  test('every change is backed up by itself, and only changes are', () async {
    final w = await ready();
    await w.until(at(29, 9));
    await w.sync.run();
    await w.sync.run(); // the first run only sent the pictures off
    expect(w.server.saved, isNotNull);
    w.server.saved = null;
    w.time = w.time.add(const Duration(hours: 1));
    await w.sync.run();
    expect(w.server.saved, isNull, reason: 'nothing changed');

    w.server.off = true;
    await w.core.thumbs('2026-12-29', true);
    expect(await w.sync.backupDue(), true);
    await expectLater(w.sync.run(), throwsA(isA<Offline>()));
    w.server.off = false;
    await w.sync.run();
    expect((w.server.saved!['outfits'] as List).where((o) => o['thumbs'] == 1).length, 1);
    expect(await w.sync.backupDue(), false);

    w.server.saved = null;
    await w.db.write('lookOnce', 'dark|x');
    await w.sync.run();
    expect(w.server.saved!['settings']['lookOnce'], 'dark|x');
  });

  test('a new phone does not put an empty backup over the old one', () async {
    final w = World(at(29, 9));
    addTearDown(w.close);
    await w.wardrobe();
    await w.sync.run();
    expect(w.server.saved, isNull);
  });

  test('the exception names the day and the reason', () => expect(NoOutfit(DateTime.utc(2026, 12, 28), 'x').reason, 'x'));
}
