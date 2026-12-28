import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/db.dart';
import '../engine/models.dart';
import '../engine/planner.dart';
import '../engine/rules.dart';
import '../engine/taste.dart';
import 'ports.dart';

/// Everything the app decides. No widgets, no server: it works the same from a screen, an alarm or a notification button.
class Core {
  Core(this.db, this.phone, {DateTime Function()? clock}) : now = clock ?? DateTime.now;
  final AppDb db;
  final Phone phone;
  final DateTime Function() now;

  static const evening = 19, planHour = 3;

  // ------------------------------------------------------------ settings
  Future<void> firstStart() async {
    // Kinds added in a later version (the watch) reach phones that started earlier; kinds the user changed stay as they are.
    for (final c in defaultCategories) {
      await db.into(db.categories).insert(CategoriesCompanion.insert(id: c.id, json: jsonEncode(c.toJson())), mode: InsertMode.insertOrIgnore);
    }
    if (await db.read('anchorMonday') != null) return;
    await db.transaction(() async {
      await db.write('anchorMonday', dayKey(mondayOf(now())));
      await db.write('darkTarget', '0.7');
    });
  }

  Future<DateTime> anchor() async => parseDay(await db.read('anchorMonday') ?? dayKey(mondayOf(now())));
  Future<double> darkTarget() async => double.tryParse(await db.read('darkTarget') ?? '') ?? 0.7;
  Future<(int, int)> quiet() async => (int.tryParse(await db.read('quietFrom') ?? '') ?? 2, int.tryParse(await db.read('quietTo') ?? '') ?? 6);
  static bool isQuiet(int hour, (int, int) q) => q.$1 <= q.$2 ? hour >= q.$1 && hour < q.$2 : hour >= q.$1 || hour < q.$2;
  Future<Taste> taste() async {
    final s = await db.read('taste');
    return s == null ? Taste() : Taste.fromJson(jsonDecode(s));
  }

  Future<void> saveTaste(Taste t) => db.write('taste', jsonEncode(t.toJson()));
  Future<void> _teach(void Function(Taste) lesson) async {
    final t = await taste();
    lesson(t);
    await saveTaste(t);
  }

  // ------------------------------------------------------------ reading
  Future<Map<String, Category>> categories() async =>
      {for (final r in await db.select(db.categories).get()) r.id: Category.fromJson(jsonDecode(r.json))};

  static Item toItem(ItemRow r, Map<String, Category> cats) => Item(
      id: r.id, name: r.name, category: cats[r.categoryId] ?? defaultCategories.first, tone: byName(Tone.values, r.tone, Tone.medium),
      colour: Lab(r.labL, r.labA, r.labB), canLayer: r.canLayer, needsIroning: r.needsIroning, active: r.active && !r.removed, description: r.description);

  Future<List<Item>> items() async {
    final cats = await categories();
    return [for (final r in await db.select(db.items).get()) toItem(r, cats)];
  }

  /// What a day's message names: the clothes, then the watch that goes with them.
  static String names(Look look, Iterable<Item> all) =>
      [look.layer, look.top, look.bottom, look.footwear, watchFor(look, all)].nonNulls.map((i) => i.name).join(', ');

  static Look? lookOf(OutfitRow o, Map<String, Item> all) {
    final t = all[o.topId], b = all[o.bottomId], f = all[o.footwearId], l = o.layerId == null ? null : all[o.layerId];
    return t == null || b == null || f == null || (o.layerId != null && l == null) ? null : Look(t, b, f, layer: l);
  }

  /// The outfit that counts for a day: the newest one that was not flagged or moved away.
  Future<OutfitRow?> outfitOn(String date) async => (await (db.select(db.outfits)
            ..where((o) => o.date.equals(date) & o.status.isIn(['planned', 'worn', 'notWorn']))
            ..orderBy([(o) => OrderingTerm.desc(o.id)])
            ..limit(1))
          .getSingleOrNull());

  Future<List<OutfitRow>> weekOutfits(DateTime monday) async => [
        for (var i = 0; i < 6; i++) await outfitOn(dayKey(monday.add(Duration(days: i)))),
      ].nonNulls.toList();

  /// Clothes that are taken this week. Not worn = free again. Clothes of an outfit moved to next week stay reserved.
  Future<Set<String>> used(DateTime monday, {String? except}) async => {
        for (final o in await weekOutfits(monday))
          if (o.date != except && o.status != 'notWorn') ...[o.topId, o.bottomId, ?o.layerId],
        for (final r in await db.select(db.reserved).get())
          if (mondayOf(parseDay(r.fromDate)) == monday) ...[r.topId, r.bottomId],
      };

  /// The last days of the week before: their shades are still too fresh for the first days of this one.
  Future<List<OutfitRow>> _justBefore(DateTime monday) async => [
        for (var i = shadeGapDays - 1; i > 0; i--) await outfitOn(dayKey(monday.subtract(Duration(days: i)))),
      ].nonNulls.toList();

  /// The outfits the shade rule looks at: the other days of the week and the last days before it. Not worn counts as not worn.
  Future<Map<DateTime, Look>> weekLooks(DateTime monday, {String? except}) async {
    final all = {for (final i in await items()) i.id: i};
    return {
      for (final o in [...await _justBefore(monday), ...await weekOutfits(monday)])
        if (o.date != except && o.status != 'notWorn') parseDay(o.date): ?lookOf(o, all),
    };
  }

  Future<Planner> planner() async {
    final all = {for (final i in await items()) i.id: i};
    final history = <PastOutfit>[
      for (final o in await (db.select(db.outfits)..where((o) => o.date.isBiggerThanValue(dayKey(now().subtract(const Duration(days: 45)))))).get())
        if (lookOf(o, all) case final look?) PastOutfit(parseDay(o.date), look, byName(OutfitStatus.values, o.status, OutfitStatus.flagged)),
    ];
    return Planner(items: all.values.toList(), scorer: Scorer(taste: await taste(), history: history, darkTarget: await darkTarget()), anchorMonday: await anchor());
  }

  // ------------------------------------------------------------ holiday
  /// The days away, both ends included, or null. A holiday that is over is forgotten.
  Future<(DateTime, DateTime)?> away() async {
    final s = await db.read('away'), parts = s?.split('|');
    if (parts == null || parts.length != 2) return null;
    final range = (parseDay(parts[0]), parseDay(parts[1]));
    if (range.$2.isBefore(day(now()))) {
      await db.write('away', null);
      return null;
    }
    return range;
  }

  static bool isAway((DateTime, DateTime)? range, DateTime d) => range != null && !d.isBefore(range.$1) && !d.isAfter(range.$2);

  /// No outfits, no ironing and no reminders on these days. Outfits already planned for them are dropped, so their clothes are free again.
  Future<void> setAway(DateTime from, DateTime to) async {
    from = day(from);
    to = day(to);
    if (to.isBefore(from)) throw const FormatException('The holiday ends before it starts.');
    if (to.isBefore(day(now()))) throw const FormatException('This holiday is already over.');
    final a = dayKey(from), b = dayKey(to);
    await db.transaction(() async {
      await db.write('away', '$a|$b');
      await (db.delete(db.outfits)..where((o) => o.date.isBetweenValues(a, b) & o.status.equals('planned'))).go();
      await (db.delete(db.ironingTasks)..where((t) => t.outfitDate.isBetweenValues(a, b))).go();
      await (db.delete(db.reserved)..where((r) => r.date.isBetweenValues(a, b))).go();
    });
    await changed();
  }

  /// "I'm back": the rest of the week is planned again.
  Future<void> back() async {
    if (await away() == null) return;
    await db.write('away', null); // the days already past have no outfits, so nothing counts as worn
    try {
      if (await planWeek()) return;
    } on NoOutfit {
      return; // the alert is stored and shown
    }
    await refresh();
  }

  // ------------------------------------------------------------ planning
  /// Sunday from 3 AM on belongs to the coming week.
  DateTime weekToPlan() {
    final t = now();
    return t.weekday == DateTime.sunday && t.hour >= planHour ? day(t).add(const Duration(days: 1)) : mondayOf(t);
  }

  /// Plans the days that have no outfit yet. Returns false when nothing was missing. Throws [NoOutfit] and stores the alert.
  /// [reroll] asks the planner for other choices than before; [jobs] hands a day's old picture job to its new outfit.
  Future<bool> planWeek({int reroll = 0, Map<String, String?> jobs = const {}}) async {
    final monday = weekToPlan(), today = day(now());
    final holiday = await away();
    final days = [
      for (var i = 0; i < 6; i++)
        if (monday.add(Duration(days: i)) case final d when !d.isBefore(today) && !isAway(holiday, d)) d,
    ];
    final open = [for (final d in days) if (await outfitOn(dayKey(d)) == null) d];
    if (open.isEmpty) return false;
    final p = await planner(), all = {for (final i in p.items) i.id: i};
    final reserved = <DateTime, Look>{
      for (final r in await db.select(db.reserved).get())
        if ((all[r.topId], all[r.bottomId], all[r.footwearId]) case (final t?, final b?, final f?)) parseDay(r.date): Look(t, b, f),
    };
    try {
      final plan = p.planWeek(open, reserved: reserved, used: await used(monday), week: await weekLooks(monday), reroll: reroll);
      await db.transaction(() async {
        await db.into(db.weekPlans).insertOnConflictUpdate(WeekPlansCompanion.insert(weekStart: dayKey(monday), startGenre: genreOf(monday, p.anchorMonday)!.name, createdAt: now()));
        for (final d in plan) {
          await _insert(d, oldJob: jobs[dayKey(d.date)]);
          await (db.delete(db.reserved)..where((r) => r.date.equals(dayKey(d.date)))).go();
        }
        await db.write('alert', null);
        await db.write('alertShown', null);
      });
    } on NoOutfit catch (e) {
      final names = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
      await db.write('alert', 'No outfit for ${names[e.date.weekday]}: ${e.reason}');
      await refresh();
      rethrow;
    }
    await changed();
    return true;
  }

  /// "Plan the week again": every planned day from tomorrow to Saturday gets a new outfit, as on Sunday at 3 AM, with the same
  /// rules. Today stays as it is: it may be worn already ("Not this one" changes it). Each day's old picture job goes to its new
  /// outfit, so the server draws the new one instead. If the wardrobe cannot fill the week, the old plan stays and [NoOutfit]
  /// is thrown. Returns the number of days planned again. Like [keepShades], the old outfits are set aside without teaching.
  Future<int> replanWeek() async {
    final monday = weekToPlan(), today = dayKey(now());
    final old = [for (final o in await weekOutfits(monday)) if (o.date.compareTo(today) > 0 && o.status == 'planned') o];
    if (old.isEmpty) return 0;
    final key = 'reroll-${dayKey(monday)}', reroll = (int.tryParse(await db.read(key) ?? '') ?? 0) + 1;
    await db.transaction(() async {
      for (final o in old) {
        await _set(o, const OutfitsCompanion(status: Value('flagged')));
      }
    });
    try {
      await planWeek(reroll: reroll, jobs: {for (final o in old) o.date: o.jobId});
    } on NoOutfit {
      await db.transaction(() async {
        for (final o in old) {
          await (db.delete(db.outfits)..where((x) => x.date.equals(o.date) & x.status.equals('planned') & x.id.isNotValue(o.id))).go();
          await _set(o, const OutfitsCompanion(status: Value('planned')));
        }
        await db.write('alert', null);
      });
      await changed();
      rethrow;
    }
    await db.write(key, '$reroll');
    return old.length;
  }

  /// The shade and shoe rules over the days still to come: from tomorrow on, a planned outfit that breaks it against the days before it
  /// is dropped, and [planWeek] gives that day another. Today stays as it is: it may be worn already. Outfits planned before
  /// the rule existed (1.6.4) are put right this way too. Returns the first day dropped, or null.
  Future<String?> keepShades() async {
    String? first;
    final today = dayKey(now()), all = {for (final i in await items()) i.id: i}, kept = <DateTime, Look>{};
    final monday = weekToPlan();
    for (final o in [...await _justBefore(monday), ...await weekOutfits(monday)]) {
      final look = lookOf(o, all);
      if (look == null || o.status == 'notWorn') continue;
      if (o.date.compareTo(today) > 0 && o.status == 'planned' && weekClash(look, parseDay(o.date), kept) != null) {
        await _set(o, const OutfitsCompanion(status: Value('flagged'))); // not a judgement of taste: flagged outfits teach nothing
        first ??= o.date;
        continue;
      }
      kept[parseDay(o.date)] = look;
    }
    return first;
  }

  /// The days that stayed can hem a dropped one in (with two pairs of shoes it may have none left). Opens the next planned
  /// day after [date] as well; false when there is none left.
  Future<bool> _reopenNext(String date) async {
    for (final o in await weekOutfits(weekToPlan())) {
      if (o.date.compareTo(date) > 0 && o.status == 'planned') {
        await _set(o, const OutfitsCompanion(status: Value('flagged')));
        return true;
      }
    }
    return false;
  }

  Future<void> _insert(DayPlan d, {String? oldJob}) => db.into(db.outfits).insert(OutfitsCompanion.insert(
      date: dayKey(d.date), genre: d.genre.name, topId: d.look.top.id, layerId: Value(d.look.layer?.id), bottomId: d.look.bottom.id,
      footwearId: d.look.footwear.id, seed: d.seed, status: 'planned', why: Value(d.why), jobId: Value(oldJob)));

  Future<(OutfitRow, Look)> _today(String date) async {
    final o = await outfitOn(date);
    final look = o == null ? null : lookOf(o, {for (final i in await items()) i.id: i});
    if (o == null || look == null) throw NoOutfit(parseDay(date), 'There is no outfit for this day.');
    return (o, look);
  }

  Future<List<OutfitRow>> _turnedDown(String date) =>
      (db.select(db.outfits)..where((o) => o.date.equals(date) & o.status.isIn(['flagged', 'moved']))).get();
  static String _key(OutfitRow o) => [o.topId, o.layerId ?? '-', o.bottomId, o.footwearId].join('|');

  /// "Not this one": the day gets the next-best outfit from clothes that are unused this week.
  Future<void> flag(String date) async {
    final (o, look) = await _today(date);
    final p = await planner(), monday = mondayOf(parseDay(date)), old = await _turnedDown(date);
    final plan = p.replan(parseDay(date), usedOtherDays: await used(monday, except: date), not: {o, ...old}.map(_key).toSet(),
        layered: look.layer != null, reroll: old.length + 1, plannedTops: await _otherTops(monday, date, p), week: await weekLooks(monday, except: date));
    await db.transaction(() async {
      await _set(o, const OutfitsCompanion(status: Value('flagged')));
      await db.into(db.pairRatings).insertOnConflictUpdate(PairRatingsCompanion.insert(topId: o.topId, bottomId: o.bottomId, rating: -1));
      await _teach((t) => t.flagged(look));
      await _insert(plan, oldJob: o.jobId);
    });
    await changed();
  }

  Future<List<Item>> _otherTops(DateTime monday, String except, Planner p) async {
    final all = {for (final i in p.items) i.id: i};
    return [for (final o in await weekOutfits(monday)) if (o.date != except) all[o.layerId ?? o.topId]].nonNulls.toList();
  }

  /// Other clothes that can take one item's place, best first.
  Future<List<Look>> swapChoices(String date, String itemId) async {
    final (_, look) = await _today(date);
    final monday = mondayOf(parseDay(date));
    return (await planner()).swaps(parseDay(date), look, look.items.firstWhere((i) => i.id == itemId),
        usedOtherDays: await used(monday, except: date), week: await weekLooks(monday, except: date));
  }

  Future<void> swap(String date, String outId, Look to) async {
    final (o, look) = await _today(date);
    final genre = byName(Genre.values, o.genre, Genre.casual);
    final broken = brokenRule(to, genre, used: await used(mondayOf(parseDay(date)), except: date), layered: to.layer != null) ??
        weekClash(to, parseDay(date), await weekLooks(mondayOf(parseDay(date)), except: date));
    if (broken != null) throw NoOutfit(parseDay(date), broken);
    await db.transaction(() async {
      await _teach((t) => t.swapped(look, look.items.firstWhere((i) => i.id == outId)));
      await _set(o, const OutfitsCompanion(status: Value('flagged')));
      await _insert(DayPlan(parseDay(date), genre, to, o.seed, 'You chose this one.'), oldJob: o.jobId);
    });
    await changed();
  }

  /// A layered outfit for this day. The outfit it replaces moves to the first day of the same genre next week.
  Future<DateTime> addLayer(String date) async {
    final (o, look) = await _today(date);
    if (look.layer != null) throw NoOutfit(parseDay(date), 'This outfit already has a layer.');
    final p = await planner(), monday = mondayOf(parseDay(date));
    final to = p.nextWeekSameGenre(parseDay(date), taken: {for (final r in await db.select(db.reserved).get()) parseDay(r.date)});
    final plan = p.replan(parseDay(date), usedOtherDays: {...await used(monday, except: date), look.top.id, look.bottom.id}, layered: true,
        plannedTops: await _otherTops(monday, date, p), week: await weekLooks(monday, except: date));
    await db.transaction(() async {
      await _set(o, const OutfitsCompanion(status: Value('moved')));
      await db.into(db.reserved).insertOnConflictUpdate(ReservedCompanion.insert(date: dayKey(to), fromDate: date, topId: o.topId, bottomId: o.bottomId, footwearId: o.footwearId));
      await _teach((t) => t.askedForLayer(plan.look));
      await _insert(plan, oldJob: o.jobId);
    });
    await changed();
    return to;
  }

  Future<void> _set(OutfitRow o, OutfitsCompanion c) => (db.update(db.outfits)..where((t) => t.id.equals(o.id))).write(c);

  /// An item was removed or switched off: coming days that use it get another outfit. This is not a judgement of taste.
  /// With [onlyBroken], days on which the item still follows every rule stay as they are.
  Future<void> withoutItem(String itemId, {bool onlyBroken = false}) async {
    String? problem;
    for (final o in await (db.select(db.outfits)..where((o) => o.date.isBiggerOrEqualValue(dayKey(now())) & o.status.equals('planned'))).get()) {
      if (![o.topId, o.layerId, o.bottomId, o.footwearId].contains(itemId)) continue;
      final p = await planner(), monday = mondayOf(parseDay(o.date)), old = await _turnedDown(o.date);
      if (onlyBroken) {
        final look = lookOf(o, {for (final i in p.items) i.id: i});
        if (look != null && brokenRule(look, byName(Genre.values, o.genre, Genre.casual), layered: o.layerId != null) == null &&
            weekClash(look, parseDay(o.date), await weekLooks(monday, except: o.date)) == null) {
          continue;
        }
      }
      try {
        final plan = p.replan(parseDay(o.date), usedOtherDays: await used(monday, except: o.date), not: old.map(_key).toSet(), layered: o.layerId != null,
            reroll: old.length + 1, plannedTops: await _otherTops(monday, o.date, p), week: await weekLooks(monday, except: o.date));
        await db.transaction(() async {
          await _set(o, const OutfitsCompanion(status: Value('flagged')));
          await _insert(plan, oldJob: o.jobId);
        });
      } on NoOutfit catch (e) {
        await _set(o, const OutfitsCompanion(status: Value('flagged')));
        problem = 'No outfit for ${o.date}: ${e.reason}';
      }
    }
    if (!onlyBroken) await (db.delete(db.reserved)..where((r) => r.topId.equals(itemId) | r.bottomId.equals(itemId) | r.footwearId.equals(itemId))).go();
    if (problem != null) await db.write('alert', problem);
    await changed();
  }

  /// Adds an item or stores corrections. Coming days are planned again only when the change breaks a rule for them.
  Future<void> saveItem(ItemsCompanion c) async {
    final id = c.id.value, before = await (db.select(db.items)..where((t) => t.id.equals(id))).getSingleOrNull();
    await db.into(db.items).insertOnConflictUpdate(c);
    if (before != null) return withoutItem(id, onlyBroken: c.active.value);
    await changed();
  }

  /// The row stays for the history; the server deletes its copy with the next sync.
  Future<void> removeItem(String id) async {
    await (db.update(db.items)..where((t) => t.id.equals(id))).write(const ItemsCompanion(removed: Value(true), active: Value(false), upload: Value(Upload.details)));
    await withoutItem(id);
  }

  /// The genre the current (from Sunday on: the coming) week starts with. Days from today on get new outfits.
  Future<void> startWith(Genre g) async {
    final monday = weekToPlan();
    if (genreOf(monday, await anchor()) == g) return;
    await db.transaction(() async {
      await db.write('anchorMonday', dayKey(g == Genre.classic ? monday : monday.subtract(const Duration(days: 7))));
      await (db.delete(db.outfits)..where((o) => o.date.isBiggerOrEqualValue(dayKey(now())) & o.status.equals('planned'))).go();
      await db.delete(db.reserved).go();
      await db.write('lookOnce', null); // light or dark follows the new order
    });
    await db.read('setupDone') == 'yes' ? await planWeek() : await refresh();
  }

  Future<void> saveCategory(Category c) => db.into(db.categories).insertOnConflictUpdate(CategoriesCompanion.insert(id: c.id, json: jsonEncode(c.toJson())));

  Future<void> forgetTaste() => db.transaction(() async {
        await db.write('taste', null);
        await db.delete(db.pairRatings).go();
      });

  Future<void> thumbs(String date, bool up) async {
    final (o, look) = await _today(date);
    if (o.thumbs == (up ? 1 : -1)) return;
    await db.transaction(() async {
      await _set(o, OutfitsCompanion(thumbs: Value(up ? 1 : -1)));
      await db.into(db.pairRatings).insertOnConflictUpdate(PairRatingsCompanion.insert(topId: o.topId, bottomId: o.bottomId, rating: up ? 1 : -1));
      await _teach((t) => t.thumbs(look, up));
    });
  }

  /// Not worn: the clothes are free again for the rest of the week.
  Future<void> markWorn(String date, bool worn) async {
    final (o, look) = await _today(date);
    final to = worn ? 'worn' : 'notWorn';
    if (o.status == to) return;
    await db.transaction(() async {
      await _set(o, OutfitsCompanion(status: Value(to)));
      await _teach((t) => worn ? t.worn(look) : t.notWorn(look));
    });
    await refresh();
  }

  // ------------------------------------------------------------ ironing
  static String sentence(List<Item> x) => x.length < 2 ? x.map((i) => i.name).join() : '${x.take(x.length - 1).map((i) => i.name).join(', ')} and ${x.last.name}';

  /// Keeps one ironing task per planned day in step with its outfit. A changed outfit starts a new task.
  Future<void> _updateIroning() async {
    final all = {for (final i in await items()) i.id: i}, today = dayKey(now());
    final tasks = {for (final t in await db.select(db.ironingTasks).get()) t.outfitDate: t};
    final current = <String>{};
    for (final o in await (db.select(db.outfits)..where((o) => o.date.isBiggerOrEqualValue(today) & o.status.equals('planned'))).get()) {
      final iron = lookOf(o, all)?.toIron ?? const [];
      if (iron.isEmpty) continue;
      current.add(o.date);
      final ids = iron.map((i) => i.id).join(',');
      if (tasks[o.date]?.itemIds == ids) continue;
      final before = tasks[o.date], doneIds = before?.done == true ? before!.itemIds.split(',').toSet() : <String>{};
      final d = parseDay(o.date);
      await db.into(db.ironingTasks).insertOnConflictUpdate(IroningTasksCompanion.insert(
          outfitDate: o.date, itemIds: ids, message: 'Iron ${iron.length == 2 ? 'both: ' : ''}${sentence(iron)}',
          done: Value(iron.every((i) => doneIds.contains(i.id))), expiresAt: DateTime(d.year, d.month, d.day, evening)));
    }
    for (final t in tasks.values) {
      if (t.outfitDate.compareTo(today) >= 0 && !current.contains(t.outfitDate)) await (db.delete(db.ironingTasks)..where((x) => x.outfitDate.equals(t.outfitDate))).go();
    }
  }

  Future<void> ironed(String date) async {
    await (db.update(db.ironingTasks)..where((t) => t.outfitDate.equals(date))).write(const IroningTasksCompanion(done: Value(true)));
    await refresh();
  }

  // ------------------------------------------------------------ messages
  /// Every message of the coming eight days, worked out from what is stored. Safe to call at any time.
  Future<List<Message>> messages() async {
    final t = now(), all = {for (final i in await items()) i.id: i}, out = <Message>[], q = await quiet();
    final tasks = {for (final x in await db.select(db.ironingTasks).get()) x.outfitDate: x}, first = await anchor(), holiday = await away();
    void add(Message m) {
      if (m.at.isAfter(t)) out.add(m.withLogo(variantFor(day(m.at), first)));
    }

    for (var i = -1; i < 8; i++) {
      final eve = DateTime(t.year, t.month, t.day + i, evening), next = DateTime(t.year, t.month, t.day + i + 1);
      final code = eve.month * 100 + eve.day; // unique within a year, the same on every call
      if (isAway(holiday, next)) continue;
      if (eve.weekday == DateTime.saturday) {
        add(Message(code * 100, eve, 'Tomorrow is your day off', 'Enjoy your Sunday.'));
        continue;
      }
      final date = dayKey(next), o = await outfitOn(date), look = o == null ? null : lookOf(o, all);
      if (o == null || look == null || o.status != 'planned') continue;
      final genre = o.genre == 'classic' ? 'Classic' : 'Casual', names = Core.names(look, all.values);
      final task = tasks[date], iron = task != null && !task.done;
      add(Message(code * 100, eve, 'Tomorrow · $genre', iron ? '$names. ${task.message}.' : names));
      if (!iron) continue;
      for (var h = 1; h < 24; h++) {
        final at = DateTime(eve.year, eve.month, eve.day, evening + h);
        if (!at.isBefore(task.expiresAt)) break;
        if (isQuiet(at.hour, q)) continue;
        add(Message(code * 100 + h, at, 'Ironing', '${task.message} for ${at.day == eve.day ? 'tomorrow' : 'today'}.', ironing: date, gone: const Duration(minutes: 59)));
      }
    }
    final alert = await db.read('alert');
    if (alert != null) {
      // Shown once per problem. The moment is remembered, so a message held back by the quiet hours does not come twice.
      final seen = await db.read('alertShown');
      DateTime? at = seen != null && seen.endsWith('|$alert') ? DateTime.tryParse(seen.substring(0, seen.indexOf('|'))) : null;
      if (at == null) {
        at = t.add(const Duration(seconds: 5));
        while (isQuiet(at!.hour, q)) {
          at = DateTime(at.year, at.month, at.day, at.hour + 1);
        }
        await db.write('alertShown', '${at.toIso8601String()}|$alert');
      }
      add(Message(1, at, 'I could not plan your week', alert));
    }
    return out;
  }

  /// The logo of the next two months, and the widget's text for as far as there are outfits.
  Future<Map<String, DayText>> days() async {
    final all = {for (final i in await items()) i.id: i}, first = await anchor(), today = day(now()), holiday = await away();
    Future<(String, bool)> about(DateTime d) async {
      if (isAway(holiday, d)) return ('Away', true);
      final g = genreOf(d, first), o = g == null ? null : await outfitOn(dayKey(d)), look = o == null ? null : lookOf(o, all);
      if (g == null) return ('Day off', true);
      final name = g == Genre.classic ? 'Classic' : 'Casual';
      return look == null ? (name, false) : ('$name: ${Core.names(look, all.values)}', true);
    }

    final out = <String, DayText>{};
    for (var i = -1; i < 60; i++) {
      final d = today.add(Duration(days: i)), known = i < 14, now = known ? await about(d) : ('', false), next = known ? await about(d.add(const Duration(days: 1))) : ('', false);
      final text = now.$1 == 'Day off' || now.$1 == 'Away' ? now.$1 : now.$1.isEmpty ? 'Open NextFit to plan your week' : 'Today · ${now.$1}';
      out[dayKey(d)] = DayText(variantFor(d, first), text, next.$2 ? 'Tomorrow · ${next.$1}' : text);
    }
    return out;
  }

  DateTime nextPlanning() {
    final t = now();
    var d = DateTime(t.year, t.month, t.day, planHour);
    while (d.weekday != DateTime.sunday || !d.isAfter(t)) {
      d = DateTime(d.year, d.month, d.day + 1, planHour);
    }
    return d;
  }

  /// Puts ironing tasks, messages and the Sunday alarm in step with what is stored.
  Future<void> refresh() async {
    await _updateIroning();
    await phone.schedule(await messages());
    await phone.wakeAt(nextPlanning());
    await phone.showDays(await days(), icon: await db.read('iconFollowsDay') != 'no');
  }

  Future<void> changed() async {
    await refresh();
    await phone.syncSoon();
  }

  // ------------------------------------------------------------ background
  /// Runs at 3 AM on Sunday, every few hours, and whenever the app opens. Catches up on anything that was missed.
  Future<void> tick() async {
    await firstStart();
    await _closePastDays();
    final started = await db.read('setupDone') == 'yes';
    if (started) {
      final dropped = await keepShades();
      try {
        while (true) {
          try {
            if (await planWeek()) return;
            break;
          } on NoOutfit {
            if (dropped == null || !await _reopenNext(dropped)) rethrow;
          }
        }
      } on NoOutfit {
        return; // the alert is stored and shown
      }
    }
    await refresh();
  }

  /// Past days without a complaint count as worn: a mild like.
  Future<void> _closePastDays() async {
    final all = {for (final i in await items()) i.id: i};
    final past = await (db.select(db.outfits)..where((o) => o.date.isSmallerThanValue(dayKey(now())) & o.status.equals('planned'))).get();
    if (past.isNotEmpty) {
      await db.transaction(() async {
        final t = await taste();
        for (final o in past) {
          await _set(o, const OutfitsCompanion(status: Value('worn')));
          if (lookOf(o, all) case final look?) t.worn(look);
        }
        await saveTaste(t);
      });
    }
    final yearAgo = dayKey(now().subtract(const Duration(days: 365)));
    await (db.delete(db.ironingTasks)..where((t) => t.outfitDate.isSmallerThanValue(dayKey(now().subtract(const Duration(days: 30)))))).go();
    await (db.delete(db.outfits)..where((o) => o.date.isSmallerThanValue(yearAgo))).go();
    await (db.delete(db.reserved)..where((r) => r.date.isSmallerThanValue(dayKey(now())))).go();
  }
}
