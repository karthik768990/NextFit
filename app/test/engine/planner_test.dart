import 'dart:math';

import 'package:nextfit/engine/models.dart';
import 'package:nextfit/engine/planner.dart';
import 'package:nextfit/engine/rules.dart';
import 'package:nextfit/engine/taste.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Planner planner(List<Item> items, {Taste? taste, List<PastOutfit> history = const [], int explore = 10}) =>
    Planner(items: items, scorer: Scorer(taste: taste ?? Taste(), history: history), anchorMonday: anchor, exploreEvery: explore);

/// Can the week be filled at all? Tries everything, so it can prove a "no".
bool possible(List<Item> items, List<DateTime> days) {
  bool go(int i, Set<String> used, Map<DateTime, Look> week) {
    if (i == days.length) return true;
    final seen = <String>{};
    for (final x in validLooks(items, genreOf(days[i], anchor)!, used: used)) {
      if (seen.add('${x.top.id}|${x.bottom.id}') && weekClash(x, days[i], week) == null && go(i + 1, {...used, ...x.limitedIds}, {...week, days[i]: x})) return true;
    }
    return false;
  }
  return go(0, {}, {});
}

void main() {
  test('1,000 random weeks: no broken rule, and never a false alarm', () {
    var planned = 0, refused = 0;
    for (var n = 0; n < 1000; n++) {
      final r = Random(n), items = wardrobe(r, extra: n.isEven ? 6 : 2);
      final monday = anchor.add(Duration(days: 7 * (r.nextInt(120) - 20)));
      final days = weekFrom(monday);
      try {
        final week = planner(items).planWeek(days);
        expect(week.length, 6);
        expect(auditWeek({for (final p in week) p.date: p.look}, anchor), isNull, reason: 'seed $n');
        planned++;
      } on NoOutfit catch (e) {
        refused++;
        expect(e.reason, isNotEmpty);
        if (n.isOdd) expect(possible(items, days), isFalse, reason: 'seed $n gave up although a week exists: ${e.reason}');
      }
    }
    expect(planned, greaterThan(450));
    expect(refused, greaterThan(20), reason: 'the tight wardrobes should also test the alarm');
  });

  test('a full-size wardrobe plans fast', () {
    final items = [
      for (var i = 0; i < 10; i++) item('s$i', 'shirt', Tone.values[i % 3]),
      for (var i = 0; i < 10; i++) item('t$i', 'tshirt', Tone.values[i % 3]),
      for (var i = 0; i < 18; i++) item('p$i', i < 9 ? 'jeans' : 'cotton_pants', Tone.values[i % 3]),
      item('w', 'sneaker', Tone.light), item('b', 'sneaker', Tone.dark), item('l', 'slipper', Tone.dark),
    ];
    final w = Stopwatch()..start();
    planner(items).planWeek(weekFrom(anchor));
    expect(w.elapsedMilliseconds, lessThan(3000));
  });

  test('genres alternate, the start flips every week, Sunday is off', () {
    Genre? g(int day) => genreOf(anchor.add(Duration(days: day)), anchor);
    expect([for (var i = 0; i < 7; i++) g(i)], [Genre.classic, Genre.casual, Genre.classic, Genre.casual, Genre.classic, Genre.casual, null]);
    expect([g(7), g(8), g(14), g(-7)], [Genre.casual, Genre.classic, Genre.classic, Genre.casual]);
  });

  test('the same date gives the same plan', () {
    final items = wardrobe(Random(4));
    keys() => [for (final p in planner(items).planWeek(weekFrom(anchor))) p.look.key];
    expect(keys(), keys());
  });

  test('a flag gives a different look from unused items', () {
    final items = wardrobe(Random(8)), p = planner(items), week = p.planWeek(weekFrom(anchor));
    final others = {for (final d in week.skip(1)) ...d.look.limitedIds};
    final again = p.replan(week[0].date, usedOtherDays: others, not: {week[0].look.key}, week: {for (final d in week.skip(1)) d.date: d.look});
    expect(again.look.key, isNot(week[0].look.key));
    expect(auditWeek({again.date: again.look, for (final d in week.skip(1)) d.date: d.look}, anchor), isNull);
  });

  test('layering: only on request, a tee under a marked shirt, and the old outfit keeps a place next week', () {
    final small = [...wardrobe(Random(3)), item('teeA', 'tshirt', Tone.light), item('open', 'shirt', Tone.dark, layer: true)];
    final items = [...small, item('spare', 'jeans', Tone.medium)]; // the moved outfit keeps its pants, so a seventh pair is needed
    final p = planner(items), week = p.planWeek(weekFrom(anchor));
    expect(week.every((d) => d.look.layer == null), isTrue);
    final moved = week[2], others = {for (final d in week) ...d.look.limitedIds}..removeAll({'teeA', 'open'});
    final layered = p.replan(moved.date, usedOtherDays: others, layered: true);
    expect(layered.look.layer!.canLayer && layered.look.top.category.id == 'tshirt', isTrue);
    final to = p.nextWeekSameGenre(moved.date);
    expect(genreOf(to, anchor), moved.genre);
    expect(to.difference(anchor).inDays, inInclusiveRange(7, 12));
    final next = p.planWeek(weekFrom(anchor.add(const Duration(days: 7))), reserved: {to: moved.look});
    expect(next.firstWhere((d) => d.date == to).look.key, moved.look.key);
    expect(auditWeek({for (final d in next) d.date: d.look}, anchor), isNull);
  });

  test('an impossible day says what is missing', () {
    final items = [for (var i = 0; i < 5; i++) item('s$i', 'shirt', Tone.dark), item('t', 'tshirt', Tone.dark), for (var i = 0; i < 8; i++) item('j$i', 'jeans', Tone.dark), item('w', 'sneaker', Tone.light)];
    expect(() => planner(items).planWeek(weekFrom(anchor)), throwsA(isA<NoOutfit>().having((e) => e.reason, 'reason', contains('casual tops'))));
    final shoes = [...items, for (var i = 0; i < 4; i++) item('u$i', 'tshirt', Tone.dark)]..removeWhere((i) => i.id == 'w');
    expect(() => planner([...shoes, item('b', 'sneaker', Tone.dark)]).planWeek(weekFrom(anchor)), throwsA(isA<NoOutfit>().having((e) => e.reason, 'reason', contains('shoes'))));
  });

  test('about 70 percent dark tops over ten weeks, and favourites do not repeat every week', () {
    final r = Random(1);
    final items = [
      for (var i = 0; i < 9; i++) item('s$i', 'shirt', Tone.values[i % 3]), for (var i = 0; i < 9; i++) item('t$i', 'tshirt', Tone.values[i % 3]),
      for (var i = 0; i < 12; i++) item('p$i', i < 7 ? 'jeans' : 'cotton_pants', anyTone(r)), item('w', 'sneaker', Tone.light), item('b', 'sneaker', Tone.dark),
    ];
    final history = <PastOutfit>[], tops = <Item>[];
    for (var w = 0; w < 10; w++) {
      final week = planner(items, history: [...history]).planWeek(weekFrom(anchor.add(Duration(days: 7 * w))));
      for (final d in week) {
        history.add(PastOutfit(d.date, d.look, OutfitStatus.worn));
        tops.add(d.look.top);
      }
    }
    final dark = tops.where((t) => t.tone == Tone.dark).length / tops.length;
    expect(dark, inInclusiveRange(0.5, 0.85));
    expect({for (final t in tops) t.id}.length, greaterThan(9));
  });

  test('swap offers only items that keep every rule', () {
    final items = wardrobe(Random(8)), p = planner(items), week = p.planWeek(weekFrom(anchor));
    final others = {for (final d in week.skip(1)) ...d.look.limitedIds};
    for (final out in week[0].look.items) {
      for (final x in p.swaps(week[0].date, week[0].look, out, usedOtherDays: others, week: {for (final d in week.skip(1)) d.date: d.look})) {
        expect(auditWeek({week[0].date: x, for (final d in week.skip(1)) d.date: d.look}, anchor), isNull);
      }
    }
  });
}
