import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../data/db.dart';
import '../engine/models.dart';
import '../engine/rules.dart';
import '../services/core.dart';
import '../services/ports.dart';
import '../services/sync.dart';
import '../services/update.dart';

/// The single place screens read from. Everything is worked out again when the database changes.
final coreProvider = Provider<Core>((_) => throw UnimplementedError());
final syncProvider = Provider<Future<Sync?> Function()>((_) => throw UnimplementedError());

/// null without a server. Tests put a stand-in here.
final updaterProvider = Provider<Future<Updater?> Function()>((_) => () async => null);
/// Where photos and pictures live on the phone.
final filesProvider = Provider<Directory>((_) => throw UnimplementedError());
final revision = StreamProvider<int>((ref) async* {
  var n = 0;
  yield n;
  await for (final _ in ref.watch(coreProvider).db.tableUpdates()) {
    yield ++n;
  }
});

/// One day as the screens show it.
class DayView {
  const DayView(this.date, this.row, this.look, this.photos, this.ironing, [this.watch]);
  final DateTime date;
  final OutfitRow row;
  final Look look;

  /// Not planned: worked out from the top, see [watchFor].
  final Item? watch;

  /// Item id to the picture on the phone, for when there is no render.
  final Map<String, String> photos;
  final IroningRow? ironing;
}

class HomeInfo {
  const HomeInfo(this.date, this.day, this.alert, this.suggestion, this.planned, this.hasBody, this.problem, [this.update, this.away]);

  /// The holiday that is on or coming.
  final (DateTime, DateTime)? away;

  /// A newer NextFit on the server.
  final AppRelease? update;
  final DateTime date;
  final DayView? day;
  final String? alert, problem;

  /// An item the app would like to ask about.
  final Item? suggestion;
  final bool planned, hasBody;
}

Map<String, String> _photos(List<ItemRow> rows) => {for (final r in rows) r.id: r.cutoutPath ?? r.photoPath};

Future<DayView?> _view(Core core, DateTime date) async {
  final o = await core.outfitOn(dayKey(date)), rows = await core.db.select(core.db.items).get(), cats = await core.categories();
  final all = {for (final r in rows) r.id: Core.toItem(r, cats)}, look = o == null ? null : Core.lookOf(o, all);
  if (o == null || look == null) return null;
  final iron = await (core.db.select(core.db.ironingTasks)..where((t) => t.outfitDate.equals(o.date))).getSingleOrNull();
  return DayView(date, o, look, _photos(rows), iron, watchFor(look, all.values));
}

/// The day Home shows: tomorrow from 7 PM on.
DateTime homeDate(DateTime t) => day(t).add(Duration(days: t.hour >= Core.evening ? 1 : 0));

/// The logo of today. Worked out again at midnight, when the app comes back to the screen, and when the settings change.
final brandProvider = FutureProvider<BrandVariant>((ref) async {
  ref.watch(revision);
  final core = ref.watch(coreProvider), t = core.now();
  final midnight = Timer(DateTime(t.year, t.month, t.day + 1).difference(t), ref.invalidateSelf);
  ref.onDispose(midnight.cancel);
  return variantFor(day(t), await core.anchor());
});

final homeProvider = FutureProvider<HomeInfo>((ref) async {
  ref.watch(revision);
  final core = ref.watch(coreProvider), t = core.now();
  final date = homeDate(t);
  final ask = (await core.taste()).suggestion(), items = await core.items();
  return HomeInfo(date, await _view(core, date), await core.db.read('alert'), items.where((i) => i.id == ask).firstOrNull,
      await core.db.read('setupDone') == 'yes', await core.db.read('bodyUploaded') == 'yes', await core.db.read('serverProblem'),
      Updater.ready(await core.db.read('updateReady')), await core.away());
});

/// The kind of day that Home shows. It sets the colour of the whole app; null is the day off.
final moodProvider = FutureProvider<Genre?>((ref) async {
  ref.watch(revision);
  final core = ref.watch(coreProvider), date = (await ref.watch(homeProvider.future)).date;
  return genreOf(date, await core.anchor());
});

/// A week that starts with a classic day is light, a week that starts with a casual day is dark. Those take turns by themselves.
ThemeMode weekLook(DateTime date, DateTime anchor) => genreOf(mondayOf(date), anchor) == Genre.casual ? ThemeMode.dark : ThemeMode.light;

/// 'lookOnce' is a press on the sun or moon. It holds until the week is over; then the rule above decides again.
ThemeMode lookOf(Map<String, String> kv, DateTime now) =>
    ThemeMode.values.where((m) => kv['lookOnce'] == onceKey(m, now)).firstOrNull ??
    (kv['anchorMonday'] == null ? ThemeMode.light : weekLook(homeDate(now), parseDay(kv['anchorMonday']!)));

String onceKey(ThemeMode m, DateTime now) => '${m.name}|${dayKey(mondayOf(homeDate(now)))}';

final lookProvider = FutureProvider<ThemeMode>((ref) async {
  await ref.watch(homeProvider.future); // looked at again every minute, like Home itself
  return lookOf(await ref.watch(settingsProvider.future), ref.read(coreProvider).now());
});

final dayProvider = FutureProvider.family<DayView?, String>((ref, date) {
  ref.watch(revision);
  return _view(ref.watch(coreProvider), parseDay(date));
});

final weekProvider = FutureProvider<List<(DateTime, Genre, DayView?, bool)>>((ref) async {
  ref.watch(revision);
  final core = ref.watch(coreProvider), monday = core.weekToPlan(), anchor = await core.anchor(), holiday = await core.away();
  return [
    for (var i = 0; i < 6; i++)
      if (monday.add(Duration(days: i)) case final d) (d, genreOf(d, anchor)!, await _view(core, d), Core.isAway(holiday, d)),
  ];
});

final wardrobeProvider = FutureProvider<(List<ItemRow>, Map<String, Category>)>((ref) async {
  ref.watch(revision);
  final core = ref.watch(coreProvider);
  final rows = await (core.db.select(core.db.items)..where((t) => t.removed.equals(false))).get();
  return (rows..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())), await core.categories());
});

final historyProvider = FutureProvider<List<DayView>>((ref) async {
  ref.watch(revision);
  final core = ref.watch(coreProvider), today = dayKey(core.now()), rows = await core.db.select(core.db.items).get(), cats = await core.categories();
  final all = {for (final r in rows) r.id: Core.toItem(r, cats)}, photos = _photos(rows);
  final past = await (core.db.select(core.db.outfits)..where((o) => o.date.isSmallerOrEqualValue(today) & o.status.isIn(['planned', 'worn', 'notWorn']))).get();
  past.sort((a, b) => a.date != b.date ? b.date.compareTo(a.date) : b.id.compareTo(a.id));
  return [
    for (final o in past)
      if (Core.lookOf(o, all) case final look?) DayView(parseDay(o.date), o, look, photos, null),
  ];
});

final settingsProvider = FutureProvider<Map<String, String>>((ref) async {
  ref.watch(revision);
  final db = ref.watch(coreProvider).db;
  return {for (final r in await db.select(db.kv).get()) r.key: r.value};
});

/// Runs one step and returns a message for the user when it did not work.
Future<String?> attempt(Future<void> Function() step) async {
  try {
    await step();
    return null;
  } on Offline catch (e) {
    return '$e Your clothes and plans on this phone still work.';
  } on ServerError catch (e) {
    return e.message;
  } on FileSystemException catch (e) {
    return 'The file could not be read: ${e.message}';
  } on Exception catch (e) {
    return '$e'.replaceFirst(RegExp(r'^(Format)?Exception: '), '');
  }
}
