import 'dart:math';

import 'package:nextfit/engine/models.dart';
import 'package:nextfit/engine/planner.dart';
import 'package:nextfit/engine/taste.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  final tee = item('tee', 'tshirt', Tone.dark), tee2 = item('tee2', 'tshirt', Tone.dark), jeans = item('jeans', 'jeans', Tone.light), cargo = item('cargo', 'cargo', Tone.dark);
  final black = item('black', 'sneaker', Tone.dark), white = item('white', 'sneaker', Tone.light);
  final a = Look(tee, jeans, black), b = Look(tee2, cargo, white);

  test('likes rise, dislikes fall, and weights stay bounded', () {
    final t = Taste();
    for (var i = 0; i < 500; i++) {
      t.thumbs(a, true);
      t.thumbs(b, false);
    }
    expect(t.score(a), greaterThan(0));
    expect(t.score(b), lessThan(0));
    expect(t.weights.values.every((w) => w.abs() <= 3), isTrue);
  });

  test('a flag blames the combination more than the items', () {
    final t = Taste()..flagged(a);
    expect(t.weights['c:tee+jeans']!, lessThan(t.weights['i:tee']!));
    expect(t.weights['i:tee']!, lessThan(0));
  });

  test('a swap blames only the item that went out', () {
    final t = Taste()..swapped(a, tee);
    expect(t.weights['i:tee']!, lessThan(0));
    expect(t.weights.containsKey('i:jeans') || t.weights.containsKey('i:black'), isFalse);
  });

  test('colour patterns carry over to an item never worn before', () {
    final t = Taste();
    for (var i = 0; i < 10; i++) {
      t.thumbs(a, true);
    }
    expect(t.score(Look(item('brandNew', 'tshirt', Tone.dark), item('newJeans', 'jeans', Tone.light), black)), greaterThan(0));
  });

  test('asks after five swaps, once, and respects a no', () {
    final t = Taste();
    for (var i = 0; i < 5; i++) {
      t.swapped(a, black);
    }
    expect(t.suggestion(), 'black');
    t.answerSuggestion('black', false);
    for (var i = 0; i < 9; i++) {
      t.swapped(a, black);
    }
    expect(t.suggestion(), isNull);
  });

  test('survives saving and loading, and reset forgets everything', () {
    final t = Taste()..thumbs(a, true)..swapped(b, white);
    final u = Taste.fromJson(t.toJson());
    expect(u.toJson(), t.toJson());
    expect((u..reset()).score(a), 0);
  });

  test('a person with a clear taste sees it after four weeks', () {
    // He dislikes cargo pants with sweatshirts and loves light jeans. Share of liked outfits, first two weeks against weeks 5 to 8.
    double run(int seed, bool learn) {
      final r = Random(seed), items = [...wardrobe(r), for (var i = 0; i < 4; i++) item('lj$i', 'jeans', Tone.light), for (var i = 0; i < 3; i++) item('cg$i', 'cargo', Tone.dark)];
      final t = Taste(), hist = <PastOutfit>[];
      bool likes(Look x) => x.bottom.id.startsWith('lj') || (x.bottom.category.id != 'cargo' && x.top.tone == Tone.dark);
      var good = 0, n = 0;
      for (var w = 0; w < 8; w++) {
        for (final d in Planner(items: items, scorer: Scorer(taste: t, history: [...hist]), anchorMonday: anchor).planWeek(weekFrom(anchor.add(Duration(days: 7 * w))))) {
          final ok = likes(d.look);
          if (w >= 4) {
            n++;
            if (ok) good++;
          }
          if (learn) t.thumbs(d.look, ok);
          hist.add(PastOutfit(d.date, d.look, OutfitStatus.worn));
        }
      }
      return good / n;
    }
    var withIt = 0.0, without = 0.0;
    for (var s = 0; s < 12; s++) {
      withIt += run(s, true) / 12;
      without += run(s, false) / 12;
    }
    printOnFailure('with learning $withIt, without $without');
    expect(withIt, greaterThan(without + 0.1));
  });
}
