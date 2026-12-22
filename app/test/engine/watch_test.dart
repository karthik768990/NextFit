import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nextfit/engine/models.dart';
import 'package:nextfit/engine/planner.dart';
import 'package:nextfit/engine/rules.dart';
import 'package:nextfit/engine/taste.dart';

import 'helpers.dart';

void main() {
  final silver = item('silver', 'watch', Tone.light, lab: const Lab(68, 0, 1)), black = item('black', 'watch', Tone.dark, lab: const Lab(14, 0, 0));
  Look look(Tone top, {Tone? layer}) => Look(item('t', layer == null ? 'shirt' : 'tshirt', top), item('p', 'jeans', Tone.medium), item('s', 'sneaker', Tone.light),
      layer: layer == null ? null : item('l', 'shirt', layer, layer: true));

  test('silver with a dark top, black with a light or medium top', () {
    expect(watchFor(look(Tone.dark), [silver, black])!.id, 'silver');
    expect(watchFor(look(Tone.medium), [silver, black])!.id, 'black');
    expect(watchFor(look(Tone.light), [black, silver])!.id, 'black');
  });

  test('the open layer is the top that shows', () {
    expect(watchFor(look(Tone.light, layer: Tone.dark), [silver, black])!.id, 'silver');
    expect(watchFor(look(Tone.dark, layer: Tone.light), [silver, black])!.id, 'black');
  });

  test('a watch that is not in use is skipped; no watch at all is fine', () {
    final away = item('silver', 'watch', Tone.light, active: false, lab: const Lab(68, 0, 1));
    expect(watchFor(look(Tone.dark), [away, black])!.id, 'black', reason: 'a preference, not a rule');
    expect(watchFor(look(Tone.dark), const []), isNull);
    expect(watchFor(look(Tone.dark), [away]), isNull);
  });

  test('the tone the user confirmed wins over the measured lightness', () {
    // A watch photographed in bad light: measured dark-ish, but marked light by the user.
    final dim = item('silver', 'watch', Tone.light, lab: const Lab(30, 0, 0));
    expect(watchFor(look(Tone.dark), [dim, black])!.id, 'silver');
  });

  test('watches in the wardrobe change nothing in the weekly plan', () {
    final r = Random(7);
    var planned = 0;
    for (var n = 0; n < 50; n++) {
      final clothes = wardrobe(r), monday = anchor.add(Duration(days: 7 * r.nextInt(8)));
      Planner p(List<Item> items) => Planner(items: items, scorer: Scorer(taste: Taste(), history: const []), anchorMonday: anchor);
      // Some random wardrobes cannot fill a week: then both must fail the same way.
      Object plan(List<Item> items) {
        try {
          return p(items).planWeek(weekFrom(monday));
        } on NoOutfit catch (e) {
          return 'no outfit: $e';
        }
      }
      final without = plan(clothes), withWatches = plan([...clothes, silver, black]);
      if (without is String) {
        expect(withWatches, without);
        continue;
      }
      planned++;
      final week = withWatches as List<DayPlan>;
      expect([for (final d in week) d.look.key], [for (final d in without as List<DayPlan>) d.look.key]);
      expect(auditWeek({for (final d in week) d.date: d.look}, anchor), isNull);
    }
    expect(planned, greaterThan(25));
  });
}
