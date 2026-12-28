import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nextfit/engine/models.dart';
import 'package:nextfit/engine/planner.dart';
import 'package:nextfit/engine/rules.dart';
import 'package:nextfit/engine/taste.dart';

import 'helpers.dart';

Planner planner(List<Item> items) => Planner(items: items, scorer: Scorer(taste: Taste(), history: const []), anchorMonday: anchor);

void main() {
  test('the colour words of your descriptions decide the shade; charcoal is grey, khaki is beige', () {
    String s(String text, [Lab lab = const Lab(50, 0, 0)]) => shadeOf(Item(id: 'x', name: 'x', category: cat('jeans'), tone: Tone.medium, colour: lab, description: text));
    expect(s('dark charcoal cargo trousers'), 'grey');
    expect(s('grey cargo trousers'), 'grey');
    expect(s('light biege cotton trousers'), 'beige', reason: 'a common misspelling');
    expect(s('khaki jeans'), 'beige');
    expect(s('a red and black  shirt with stripes'), 'red', reason: 'the first colour counts');
    expect(s('a polka dot pattern  denim blue button-up shirt'), 'blue');
    expect(s('a navy button-up pattern shirt'), 'navy');
    expect(s('an off-white linen shirt'), 'white');
    expect(s('a plain shirt', const Lab(12, 0, 0)), 'black', reason: 'no colour word: the measured colour');
    expect(s('a plain shirt', const Lab(45, 10, -45)), 'blue');
  });

  test('your trousers today: grey 3, beige 3, blue 1 cannot fill six days; the reason says what to add', () {
    final items = [
      item('c1', 'jeans', Tone.medium, colour: 'charcoal'), item('c2', 'cargo', Tone.light, colour: 'grey'), item('c3', 'cargo', Tone.medium, colour: 'dark charcoal'),
      item('b1', 'cargo', Tone.light, colour: 'beige'), item('b2', 'jeans', Tone.medium, colour: 'khaki'), item('b3', 'cotton_pants', Tone.light, colour: 'light biege'),
      item('d1', 'jeans', Tone.medium, colour: 'light blue'),
      for (final (n, c) in ['navy', 'green', 'red', 'white', 'pink', 'purple'].indexed) item('s$n', 'shirt', Tone.dark, colour: c),
      for (final (n, c) in ['black', 'blue', 'yellow', 'orange', 'brown', 'grey'].indexed) item('t$n', 'tshirt', Tone.dark, colour: c),
      item('w', 'sneaker', Tone.light), item('k', 'sneaker', Tone.dark), item('l', 'slipper', Tone.dark),
    ];
    expect(() => planner(items).planWeek(weekFrom(anchor)),
        throwsA(isA<NoOutfit>().having((e) => e.reason, 'reason', allOf(contains('6 more pants'), contains('only 5'), contains('beige 2, grey 2, blue 1'), contains('another shade')))));
    // One pair in a new shade, and the week works.
    final more = [...items, item('o1', 'cargo', Tone.medium, colour: 'olive')];
    final week = planner(more).planWeek(weekFrom(anchor));
    expect(auditWeek({for (final d in week) d.date: d.look}, anchor), isNull);
  });

  test('many greys: never more than two grey tops or pants a week, and at least two days in between', () {
    for (var n = 0; n < 60; n++) {
      final r = Random(n);
      String c() => r.nextInt(3) == 0 ? ['grey', 'charcoal', 'dark grey', 'ash'][r.nextInt(4)] : colours[r.nextInt(colours.length)];
      final items = [
        for (var i = 0; i < 8; i++) item('s$i', 'shirt', Tone.values[r.nextInt(3)], colour: c(), layer: r.nextBool()),
        for (var i = 0; i < 8; i++) item('t$i', ['tshirt', 'sweatshirt', 'hoodie'][r.nextInt(3)], Tone.values[r.nextInt(3)], colour: c()),
        for (var i = 0; i < 8; i++) item('p$i', ['jeans', 'cargo', 'cotton_pants'][r.nextInt(3)], Tone.medium, colour: c()),
        item('w', 'sneaker', Tone.light), item('k', 'sneaker', Tone.dark), item('l', 'slipper', Tone.dark),
      ];
      try {
        final week = planner(items).planWeek(weekFrom(anchor.add(Duration(days: 7 * r.nextInt(4)))));
        expect(auditWeek({for (final d in week) d.date: d.look}, anchor), isNull, reason: 'seed $n');
      } on NoOutfit catch (e) {
        expect(e.reason, isNotEmpty);
      }
    }
  });

  test('the two days in between carry over into the next week; the twice a week does not', () {
    Look look(String pants) => Look(item('s', 'shirt', Tone.dark, colour: 'navy'), item('p', 'jeans', Tone.medium, colour: pants), item('w', 'sneaker', Tone.light));
    Look other(String top, String pants) => Look(item('s2', 'shirt', Tone.dark, colour: top), item('p2', 'jeans', Tone.medium, colour: pants), item('w', 'sneaker', Tone.light));
    final saturday = anchor.add(const Duration(days: 5)), monday = anchor.add(const Duration(days: 7));
    final before = {saturday: other('red', 'grey')};
    expect(shadeClash(look('grey'), monday, before), 'grey pants need two days in between');
    expect(shadeClash(look('grey'), monday.add(const Duration(days: 1)), before), isNull, reason: 'Tuesday is far enough');
    final twice = {anchor.add(const Duration(days: 1)): other('red', 'grey'), anchor.add(const Duration(days: 4)): other('green', 'grey')};
    expect(shadeClash(look('grey'), monday.add(const Duration(days: 1)), twice), isNull, reason: 'a new week starts a new count');
  });

  test('the same shoes are never worn two days in a row, also from Saturday to Monday; one pair is not enough', () {
    Look look(String id) => Look(item('s', 'shirt', Tone.dark, colour: 'navy'), item('p', 'jeans', Tone.medium, colour: 'blue'), item(id, 'sneaker', Tone.dark));
    final saturday = anchor.add(const Duration(days: 5)), monday = anchor.add(const Duration(days: 7)), week = {saturday: look('k')};
    expect(shoeClash(look('k'), monday, week), 'The same shoes two days in a row');
    expect(shoeClash(look('k2'), monday, week), isNull, reason: 'another pair, also black');
    expect(shoeClash(look('k'), monday.add(const Duration(days: 1)), week), isNull);
    final clothes = [
      for (final (n, c) in ['grey', 'navy', 'green', 'red', 'white', 'pink'].indexed) item('s$n', 'shirt', Tone.dark, colour: c),
      for (final (n, c) in ['black', 'blue', 'yellow', 'orange', 'brown', 'purple'].indexed) item('t$n', 'tshirt', Tone.dark, colour: c),
      for (final (n, c) in ['black', 'blue', 'beige', 'brown', 'green', 'navy', 'white', 'red'].indexed) item('p$n', 'jeans', Tone.medium, colour: c),
    ];
    expect(() => planner([...clothes, item('w', 'sneaker', Tone.light)]).planWeek(weekFrom(anchor)),
        throwsA(isA<NoOutfit>().having((e) => e.reason, 'reason', contains('two days in a row'))));
    final two = planner([...clothes, item('w', 'sneaker', Tone.light), item('k', 'sneaker', Tone.dark)]).planWeek(weekFrom(anchor));
    final shoes = [for (final d in two) d.look.footwear.id];
    for (var i = 1; i < 6; i++) {
      expect(shoes[i], isNot(shoes[i - 1]), reason: '$shoes');
    }
  });

  test('a new outfit for one day and the swap choices keep the shades of the other days', () {
    final items = [
      for (final (n, c) in ['grey', 'charcoal', 'navy', 'green', 'red', 'white', 'pink'].indexed) item('s$n', 'shirt', Tone.dark, colour: c),
      for (final (n, c) in ['grey', 'black', 'blue', 'yellow', 'orange', 'brown', 'purple'].indexed) item('t$n', 'tshirt', Tone.dark, colour: c),
      for (final (n, c) in ['black', 'blue', 'beige', 'brown', 'green', 'navy', 'white', 'red'].indexed) item('p$n', n.isEven ? 'jeans' : 'cotton_pants', Tone.medium, colour: c),
      item('w', 'sneaker', Tone.light), item('k', 'sneaker', Tone.dark), item('l', 'slipper', Tone.dark),
    ];
    final p = planner(items), week = p.planWeek(weekFrom(anchor));
    final others = {for (final d in week.skip(1)) d.date: d.look};
    final used = {for (final l in others.values) ...l.limitedIds};
    for (var reroll = 1; reroll < 6; reroll++) {
      final again = p.replan(week.first.date, usedOtherDays: used, reroll: reroll, week: others);
      expect(auditWeek({again.date: again.look, ...others}, anchor), isNull);
    }
    for (final out in [week.first.look.top, week.first.look.bottom]) {
      for (final x in p.swaps(week.first.date, week.first.look, out, usedOtherDays: used, week: others)) {
        expect(shadeClash(x, week.first.date, others), isNull);
      }
    }
  });
}
