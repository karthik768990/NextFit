import 'dart:math';

import 'models.dart';
import 'rules.dart';

/// What the app has learned: one weight per item, pair and colour pattern. Small on purpose: about 300 decisions a year.
class Taste {
  Taste([Map<String, double>? weights, Map<String, int>? seen, Map<String, int>? swaps, Set<String>? declined])
      : weights = weights ?? {}, seen = seen ?? {}, swaps = swaps ?? {}, declined = declined ?? {};
  final Map<String, double> weights;

  /// How often a feature got feedback. Rarely seen means unsure.
  final Map<String, int> seen;

  /// How often an item was swapped out, for "lower its priority?".
  final Map<String, int> swaps;
  final Set<String> declined;

  Map<String, dynamic> toJson() => {'weights': weights, 'seen': seen, 'swaps': swaps, 'declined': [...declined]};
  factory Taste.fromJson(Map<String, dynamic> j) => Taste(
      {for (final e in (j['weights'] as Map? ?? {}).entries) e.key: (e.value as num).toDouble()},
      {for (final e in (j['seen'] as Map? ?? {}).entries) e.key: (e.value as num).toInt()},
      {for (final e in (j['swaps'] as Map? ?? {}).entries) e.key: (e.value as num).toInt()},
      {for (final d in j['declined'] as List? ?? []) d as String});

  static String pattern(Item a, Item b) => 'p:${_look(a)}>${_look(b)}';
  static String _look(Item i) => '${i.tone.name}-${i.colour.neutral ? 'neutral' : 'colour'}';

  static List<String> features(Look x) => [
        for (final i in x.items) 'i:${i.id}',
        'c:${x.top.id}+${x.bottom.id}',
        'c:${x.bottom.id}+${x.footwear.id}',
        pattern(x.top, x.bottom),
        pattern(x.bottom, x.footwear),
        if (x.layer != null) ...['c:${x.layer!.id}+${x.top.id}', 'layered'],
      ];

  double score(Look x) => features(x).fold(0.0, (s, f) => s + (weights[f] ?? 0));

  /// 0 = well known, 1 = never judged.
  double doubt(Look x) {
    final f = features(x);
    return f.fold(0.0, (s, k) => s + 1 / sqrt(1 + (seen[k] ?? 0))) / f.length;
  }

  /// One step of logistic regression: [like] from 0 (disliked) to 1 (liked), [strength] how clear the signal is.
  void learn(Look x, double like, double strength, {Set<String>? only}) {
    final f = [for (final k in features(x)) if (only == null || only.contains(k)) k];
    final guess = 1 / (1 + exp(-score(x)));
    final step = (like - guess) * strength;
    for (final k in f) {
      final rate = 0.9 / sqrt(1 + (seen[k] ?? 0) * 0.25);
      weights[k] = ((weights[k] ?? 0) * 0.995 + rate * step / sqrt(f.length)).clamp(-3.0, 3.0);
      seen[k] = (seen[k] ?? 0) + 1;
    }
  }

  void thumbs(Look x, bool up) => learn(x, up ? 1 : 0, 1.0);

  /// The combination was wrong, not each item: items themselves are blamed much less.
  void flagged(Look x) {
    final items = {for (final i in x.items) 'i:${i.id}'};
    learn(x, 0, 1.4, only: {...features(x)}.difference(items));
    learn(x, 0, 0.3, only: items);
  }

  /// Only the item that was replaced did not fit; the rest was fine.
  void swapped(Look before, Item out) {
    learn(before, 0, 1.0, only: {for (final f in features(before)) if (f.contains(out.id)) f});
    swaps[out.id] = (swaps[out.id] ?? 0) + 1;
  }

  void notWorn(Look x) => learn(x, 0, 0.35);
  void worn(Look x) => learn(x, 1, 0.35);
  void askedForLayer(Look x) => learn(x, 1, 0.5, only: {'layered'});

  /// An item to ask about: "You've swapped it 5 times. Lower its priority?"
  String? suggestion() {
    for (final e in swaps.entries) {
      if (e.value >= 5 && !declined.contains(e.key)) return e.key;
    }
    return null;
  }

  void answerSuggestion(String itemId, bool yes) {
    if (yes) weights['i:$itemId'] = (weights['i:$itemId'] ?? 0) - 1.0;
    swaps.remove(itemId);
    if (!yes) declined.add(itemId);
  }

  void reset() {
    weights.clear();
    seen.clear();
    swaps.clear();
    declined.clear();
  }
}

/// One reason with its share of the score, for the "Why this outfit?" line.
class Reason {
  const Reason(this.text, this.points);
  final String text;
  final double points;
}

class Scorer {
  Scorer({required this.taste, required this.history, this.darkTarget = 0.7});
  final Taste taste;
  final List<PastOutfit> history;
  final double darkTarget;

  /// [plannedTops]: tops of this week's other days, so the dark share is steered over the whole fortnight.
  List<Reason> reasons(Look x, Genre genre, DateTime date, {List<Item> plannedTops = const []}) {
    final worn = [for (final p in history) if (p.status == OutfitStatus.worn || p.status == OutfitStatus.planned) p];
    final recent = [for (final p in worn) if (date.difference(p.date).inDays.abs() <= 14) p.look.top, ...plannedTops];
    // 1. Dark preference.
    final dark = recent.isEmpty ? darkTarget : recent.where((t) => t.tone == Tone.dark).length / recent.length;
    final wantDark = ((darkTarget - dark) * 2.5 + (darkTarget - 0.5) * 1.5).clamp(-1.5, 1.5);
    final top = x.layer ?? x.top;
    final out = <Reason>[
      Reason(top.tone == Tone.dark ? 'dark tops suit you' : 'a lighter top for balance', top.tone == Tone.dark ? wantDark : top.tone == Tone.light ? -wantDark : 0),
    ];
    // 2. Recency: full points after four weeks.
    double rest(Item i) {
      var days = 28;
      for (final p in worn) {
        if (p.date.isBefore(date) && p.look.items.any((o) => o.id == i.id)) days = min(days, date.difference(p.date).inDays);
      }
      return days / 28;
    }
    out.add(Reason('not worn for a while', 1.2 * rest(x.top) + 0.8 * rest(x.bottom) - 1.0));
    // 3. Top and pants harmony.
    out.add(harmony(top, x.bottom));
    if (x.layer != null) out.add(Reason('the layer stands out from the T-shirt', x.layer!.tone != x.top.tone ? 0.5 : -0.5));
    // 4. Light pants on a classic day: sneakers rather than the slipper.
    if (genre == Genre.classic && x.bottom.tone == Tone.light) {
      out.add(Reason('sneakers go well with light pants', x.footwear.category.id == 'sneaker' ? 0.6 : -0.3));
    }
    // 5. The shoes blend into the outfit.
    out.add(shoeHarmony(top, x.bottom, x.footwear));
    out.add(Reason('you liked similar outfits', taste.score(x)));
    return out;
  }

  /// White goes with everything. Black ties in with cool and dark clothes, brown with warm and earthy ones.
  static Reason shoeHarmony(Item top, Item pants, Item shoes) {
    final s = shadeOf(shoes), worn = {shadeOf(top), shadeOf(pants)};
    final echo = worn.contains(s) ? 0.3 : 0.0;
    final fit = switch (s) {
      'white' => 0.2,
      'black' => const {'black', 'grey', 'white', 'navy', 'blue'}.contains(shadeOf(pants)) ? 0.3 : -0.2,
      'brown' => const {'brown', 'beige', 'blue', 'navy', 'green', 'white'}.contains(shadeOf(pants)) ? 0.3 : -0.4,
      _ => 0.0,
    };
    return Reason('the shoes blend with the outfit', fit + echo);
  }

  static Reason harmony(Item top, Item pants) {
    if (top.tone == Tone.dark && pants.tone == Tone.light) return const Reason('a dark top on light pants', 0.8);
    if (!top.colour.neutral && !pants.colour.neutral) {
      final a = atan2(top.colour.b, top.colour.a), b = atan2(pants.colour.b, pants.colour.a);
      var d = (a - b).abs() * 180 / pi;
      if (d > 180) d = 360 - d;
      if (top.colour.chroma > 30 && pants.colour.chroma > 30 && d > 50) return const Reason('the colours clash', -1.0);
      return d < 30 ? const Reason('the colours match', 0.2) : const Reason('the colours are mixed', -0.2);
    }
    return top.tone == pants.tone && top.colour.neutral && pants.colour.neutral
        ? const Reason('one tone from head to toe', -0.1)
        : const Reason('neutral colours go with anything', 0.3);
  }

  double score(Look x, Genre genre, DateTime date, {List<Item> plannedTops = const []}) =>
      reasons(x, genre, date, plannedTops: plannedTops).fold(0.0, (s, r) => s + r.points);

  /// The two strongest reasons in one sentence.
  String why(Look x, Genre genre, DateTime date, {List<Item> plannedTops = const [], bool exploring = false}) {
    if (exploring) return 'Something new: I am less sure about this one. Tell me what you think.';
    final r = reasons(x, genre, date, plannedTops: plannedTops).where((r) => r.points > 0.15).toList()..sort((a, b) => b.points.compareTo(a.points));
    if (r.isEmpty) return 'The best match among the clothes that are still free this week.';
    final s = r.take(2).map((r) => r.text).join(', and ');
    return '${s[0].toUpperCase()}${s.substring(1)}.';
  }
}

/// Also used by the planner; kept here so tests can check both against the same rules.
bool isValid(Look x, Genre g, Set<String> used, {bool layered = false}) => brokenRule(x, g, used: used, layered: layered) == null;
