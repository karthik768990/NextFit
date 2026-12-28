import 'dart:math';

import 'models.dart';
import 'rules.dart';
import 'taste.dart';

class DayPlan {
  const DayPlan(this.date, this.genre, this.look, this.seed, this.why, {this.exploring = false, this.reserved = false});
  final DateTime date;
  final Genre genre;
  final Look look;
  final int seed;
  final String why;
  final bool exploring, reserved;
}

/// Thrown when a day cannot be filled. No rule is relaxed silently.
class NoOutfit implements Exception {
  NoOutfit(this.date, this.reason);
  final DateTime date;
  final String reason;
  @override
  String toString() => reason;
}

const shadesTooFew = 'Every free top or pair of pants left for this day is a shade already worn twice this week, or two days ago or less. '
    'Add clothes in other shades.';

const shoesInARow = 'The only shoes left for this day are worn the day before or after, and the same shoes are never worn two days in a row. '
    'Add another pair of shoes.';

class Planner {
  Planner({required this.items, required this.scorer, required this.anchorMonday, this.exploreEvery = 10});
  final List<Item> items;
  final Scorer scorer;
  final DateTime anchorMonday;

  /// About one day in ten tries something the app is less sure about.
  final int exploreEvery;

  static int seedFor(DateTime d, [int reroll = 0]) => d.year * 10000 + d.month * 100 + d.day + reroll * 100000000;

  /// Plans [days] together. [reserved] holds outfits moved here by layering; [used] what the rest of the week already takes,
  /// [week] the outfits of its other days (for the shades).
  List<DayPlan> planWeek(List<DateTime> days,
      {Map<DateTime, Look> reserved = const {}, Set<String> used = const {}, Map<DateTime, Look> week = const {}, int reroll = 0}) {
    final open = [for (final d in days) if (genreOf(d, anchorMonday) != null) day(d)];
    final done = <DateTime, DayPlan>{};
    final taken = {...used};
    Map<DateTime, Look> worn() => {...week, for (final p in done.values) p.date: p.look};
    for (final d in open) {
      final r = reserved[d], g = genreOf(d, anchorMonday)!;
      if (r == null) continue;
      // If only its shoes were worn the day before or after, the clothes still come, with other shoes.
      final choices = [r, for (final f in items) if (f.slot == Slot.footwear && f.id != r.footwear.id) Look(r.top, r.bottom, f, layer: r.layer)];
      for (final x in choices) {
        if (isValid(x, g, taken, layered: x.layer != null) && weekClash(x, d, worn()) == null) {
          done[d] = DayPlan(d, g, x, seedFor(d), 'Moved here from last week, when you asked for a layer.', reserved: true);
          taken.addAll(x.limitedIds);
          break;
        }
      }
    }
    final rest = [for (final d in open) if (!done.containsKey(d)) d];
    if (rest.isEmpty) return [for (final d in open) done[d]!];
    // The days with the fewest choices go first, so an early easy day cannot use up what a later one needs.
    final choices = {for (final d in rest) d: validLooks(items, genreOf(d, anchorMonday)!, used: taken).length};
    for (final d in rest) {
      if (choices[d] == 0) throw NoOutfit(d, whyEmpty(items, genreOf(d, anchorMonday)!, used: taken));
    }
    final order = [...rest]..sort((a, b) => choices[a] != choices[b] ? choices[a]!.compareTo(choices[b]!) : a.compareTo(b));
    final blocked = _impossible(order, taken, worn());
    if (blocked != null) throw blocked;
    var steps = 0;
    DateTime deepest = order.first;
    var reached = -1;
    Set<String> atDeepest = taken;
    bool fill(int i, Set<String> used) {
      if (i == order.length) return true;
      final d = order[i], g = genreOf(d, anchorMonday)!;
      if (i > reached) {
        reached = i;
        deepest = d;
        atDeepest = used;
      }
      final tops = [for (final p in done.values) p.look.layer ?? p.look.top], context = worn();
      for (final (look, exploring) in _ranked(d, g, used, tops, reroll)) {
        if (weekClash(look, d, context) != null) continue; // cheap: not counted as a search step
        if (++steps > 20000) return false;
        done[d] = DayPlan(d, g, look, seedFor(d, reroll), scorer.why(look, g, d, plannedTops: tops, exploring: exploring), exploring: exploring);
        final next = {...used, ...look.limitedIds};
        if (_impossible(order.sublist(i + 1), next, worn()) == null && fill(i + 1, next)) return true;
        done.remove(d);
      }
      return false;
    }
    if (!fill(0, taken)) {
      final g = genreOf(deepest, anchorMonday)!;
      throw NoOutfit(deepest, validLooks(items, g, used: atDeepest).isEmpty ? whyEmpty(items, g, used: atDeepest) : shadesTooFew);
    }
    return [for (final d in open) done[d]!];
  }

  /// Counts whether enough different tops and pants are left for the open days. Cheap, and it stops hopeless searches early.
  NoOutfit? _impossible(List<DateTime> days, Set<String> used, [Map<DateTime, Look> worn = const {}]) {
    if (days.isEmpty) return null;
    // Two of a shade at most: grey trousers count once for all grey ones.
    for (final slot in [Slot.top, Slot.bottom]) {
      final what = slot == Slot.top ? 'tops' : 'pants', had = <String, int>{}, free = <String, int>{};
      for (final MapEntry(key: d, value: l) in worn.entries) {
        if (mondayOf(d) != mondayOf(days.first)) continue; // the week before does not count towards this week's two
        for (final i in shaded(l)) {
          if (shadeGroup(i) == what) had[shadeOf(i)] = (had[shadeOf(i)] ?? 0) + 1;
        }
      }
      for (final i in items) {
        if (i.active && i.slot == slot && !used.contains(i.id)) free[shadeOf(i)] = (free[shadeOf(i)] ?? 0) + 1;
      }
      final room = {for (final MapEntry(key: s, value: n) in free.entries) if (min(n, 2 - (had[s] ?? 0)) > 0) s: min(n, 2 - (had[s] ?? 0))};
      final can = room.values.fold(0, (a, b) => a + b);
      if (can < days.length) {
        final sorted = [...days]..sort();
        final list = (room.entries.toList()..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key))).map((e) => '${e.key} ${e.value}').join(', ');
        return NoOutfit(sorted[can], 'This needs ${days.length} more $what, at most two of a shade, but yours give only $can${list.isEmpty ? '' : ' ($list)'}. '
            'Add $what in another shade.');
      }
    }
    for (final slot in [Slot.top, Slot.bottom]) {
      for (final set in [{Genre.classic}, {Genre.casual}, {Genre.classic, Genre.casual}]) {
        final need = [for (final d in days) if (set.contains(genreOf(d, anchorMonday))) d];
        if (need.isEmpty) continue;
        bool wearable(Item i) => slot != Slot.bottom || items.any((f) => f.active && f.slot == Slot.footwear && f.category.genres.any((g) => set.contains(g) && i.category.genres.contains(g)) && tonesFit(i.tone, f.tone));
        final have = items.where((i) => i.active && i.slot == slot && i.category.genres.any(set.contains) && !used.contains(i.id) && wearable(i)).length;
        if (have < need.length) {
          final kind = set.length == 2 ? '' : '${set.first.name} ';
          final what = slot == Slot.top ? '${kind}tops' : 'pants that fit ${kind.isEmpty ? '' : '${kind}days and '}your shoes';
          return NoOutfit(need[have], 'This needs ${need.length} different $what, but only $have ${have == 1 ? 'is' : 'are'} free.');
        }
      }
    }
    // Shoes: two days in a row that both have only the same one pair can never be filled.
    Set<String> shoesOn(DateTime d) {
      if (worn[d] case final l?) return {l.footwear.id};
      final g = genreOf(d, anchorMonday);
      return {for (final i in items) if (i.active && i.slot == Slot.footwear && i.category.genres.contains(g)) i.id};
    }
    for (final d in [...days]..sort()) {
      final mine = shoesOn(d);
      for (final n in daysBeside(d)) {
        if (mine.length == 1 && (days.contains(n) || worn.containsKey(n)) && shoesOn(n).length == 1 && shoesOn(n).contains(mine.single)) {
          return NoOutfit(d, shoesInARow);
        }
      }
    }
    return null;
  }

  /// Best first, with a seeded random pick among the top three at the front.
  Iterable<(Look, bool)> _ranked(DateTime d, Genre g, Set<String> used, List<Item> tops, int reroll, {bool layered = false, Set<String> not = const {}}) {
    final all = [for (final x in validLooks(items, g, used: used, layered: layered)) if (!not.contains(x.key)) (x, scorer.score(x, g, d, plannedTops: tops))];
    all.sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$1.key.compareTo(b.$1.key));
    if (all.isEmpty) return const [];
    final rnd = Random(seedFor(d, reroll));
    final explore = exploreEvery > 0 && all.length > 3 && rnd.nextInt(exploreEvery) == 0;
    final int pick;
    if (explore) {
      // Among the better half: the look with the most unknown parts.
      final half = all.sublist(0, max(4, all.length ~/ 2));
      var best = 0;
      for (var i = 1; i < half.length; i++) {
        if (scorer.taste.doubt(half[i].$1) > scorer.taste.doubt(half[best].$1) + 1e-9) best = i;
      }
      pick = best;
    } else {
      // The top three, but not the same top three times.
      final front = <int>[];
      for (var i = 0; i < all.length && front.length < 3; i++) {
        if (front.every((f) => all[f].$1.top.id != all[i].$1.top.id || all[f].$1.bottom.id != all[i].$1.bottom.id)) front.add(i);
      }
      pick = front[rnd.nextInt(front.length)];
    }
    final first = all.removeAt(pick);
    return [(first.$1, explore), for (final x in all) (x.$1, false)];
  }

  /// A new outfit for one day: after a flag, or with a layer. [not] are looks that were already turned down.
  DayPlan replan(DateTime date,
      {required Set<String> usedOtherDays, Set<String> not = const {}, bool layered = false, int reroll = 1, List<Item> plannedTops = const [], Map<DateTime, Look> week = const {}}) {
    final d = day(date), g = genreOf(d, anchorMonday);
    if (g == null) throw NoOutfit(d, 'Sunday is your day off.');
    final r = [for (final x in _ranked(d, g, usedOtherDays, plannedTops, reroll, layered: layered, not: not)) if (weekClash(x.$1, d, week) == null) x];
    if (r.isEmpty) {
      final left = validLooks(items, g, used: usedOtherDays, layered: layered);
      throw NoOutfit(d, left.isEmpty ? whyEmpty(items, g, used: usedOtherDays, layered: layered)
          : left.every((x) => shadeClash(x, d, week) != null) ? shadesTooFew
          : left.every((x) => weekClash(x, d, week) != null) ? shoesInARow : 'You have turned down every outfit that is still possible for this day.');
    }
    final (look, exploring) = r.first;
    return DayPlan(d, g, look, seedFor(d, reroll), scorer.why(look, g, d, plannedTops: plannedTops, exploring: exploring), exploring: exploring);
  }

  /// Items that can take the place of [out] on that day without breaking a rule, best first.
  List<Look> swaps(DateTime date, Look now, Item out, {required Set<String> usedOtherDays, Map<DateTime, Look> week = const {}}) {
    final d = day(date), g = genreOf(d, anchorMonday)!;
    final looks = [
      for (final i in items)
        if (i.active && i.id != out.id)
          if (out.id == now.layer?.id) Look(now.top, now.bottom, now.footwear, layer: i)
          else if (i.slot == out.slot)
            Look(out.id == now.top.id ? i : now.top, out.id == now.bottom.id ? i : now.bottom, out.id == now.footwear.id ? i : now.footwear, layer: now.layer),
    ].where((x) => isValid(x, g, usedOtherDays, layered: now.layer != null) && weekClash(x, d, week) == null).toList();
    looks.sort((a, b) => scorer.score(b, g, d).compareTo(scorer.score(a, g, d)));
    return looks;
  }

  /// Where a displaced outfit goes: the first day of the same genre next week.
  DateTime nextWeekSameGenre(DateTime date, {Set<DateTime> taken = const {}}) {
    final g = genreOf(date, anchorMonday), monday = mondayOf(date).add(const Duration(days: 7));
    for (var i = 0; i < 6; i++) {
      final d = monday.add(Duration(days: i));
      if (genreOf(d, anchorMonday) == g && !taken.contains(d)) return d;
    }
    return monday.add(const Duration(days: 7));
  }
}
