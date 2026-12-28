import 'dart:math';

import 'models.dart';

/// The genre of a day: classic and casual alternate from Monday to Saturday, and the first one flips every week. Null on Sunday.
Genre? genreOf(DateTime date, DateTime anchorMonday) {
  if (date.weekday == DateTime.sunday) return null;
  final weeks = mondayOf(date).difference(mondayOf(anchorMonday)).inDays ~/ 7;
  final even = (weeks + date.weekday - 1).isEven;
  return even ? Genre.classic : Genre.casual;
}

/// The logo of a day. It changes at midnight, also while Home already shows tomorrow.
enum BrandVariant { classic, casual, dayoff }

BrandVariant variantFor(DateTime date, DateTime anchorMonday) =>
    switch (genreOf(date, anchorMonday)) { Genre.classic => BrandVariant.classic, Genre.casual => BrandVariant.casual, null => BrandVariant.dayoff };

bool tonesFit(Tone pants, Tone shoes) => pants == Tone.medium || shoes == Tone.medium || pants != shoes;

/// Why a look breaks a hard rule, or null when it is fine. Hard rules are never relaxed.
String? brokenRule(Look x, Genre genre, {Set<String> used = const {}, bool layered = false}) {
  if (x.items.any((i) => !i.active)) return 'An inactive item was picked';
  if (x.top.slot != Slot.top || x.bottom.slot != Slot.bottom || x.footwear.slot != Slot.footwear) return 'An item is in the wrong place';
  if (x.limitedIds.any(used.contains)) return 'An item is already used this week';
  if (layered != (x.layer != null)) return layered ? 'A layer was asked for' : 'Layering was not asked for';
  if (layered) {
    if (!x.layer!.canLayer || x.layer!.id == x.top.id) return 'This item cannot be a layer';
    if (x.top.category.id != underLayer) return 'Only a T-shirt goes under a layer';
  } else if (!x.top.category.genres.contains(genre)) {
    return 'The top is not for a ${genre.name} day';
  }
  if (!x.bottom.category.genres.contains(genre)) return 'The pants are not for a ${genre.name} day';
  if (!x.footwear.category.genres.contains(genre)) return 'The shoes are not for a ${genre.name} day';
  if (!tonesFit(x.bottom.tone, x.footwear.tone)) return 'Pants and shoes have the same tone';
  return null;
}

const underLayer = 'tshirt';

/// Every valid look for a day.
List<Look> validLooks(List<Item> items, Genre genre, {Set<String> used = const {}, bool layered = false}) {
  final free = [for (final i in items) if (i.active && !used.contains(i.id)) i];
  final tops = [for (final i in free) if (i.slot == Slot.top && (layered ? i.category.id == underLayer : i.category.genres.contains(genre))) i];
  final layers = layered ? [for (final i in free) if (i.canLayer) i] : [null];
  final pants = [for (final i in free) if (i.slot == Slot.bottom && i.category.genres.contains(genre)) i];
  final shoes = [for (final i in items) if (i.active && i.slot == Slot.footwear && i.category.genres.contains(genre)) i];
  return [
    for (final b in pants)
      for (final f in shoes)
        if (tonesFit(b.tone, f.tone))
          for (final t in tops)
            for (final l in layers)
              if (l?.id != t.id) Look(t, b, f, layer: l),
  ];
}

/// Says in plain words what is missing for a day that cannot be filled.
String whyEmpty(List<Item> items, Genre genre, {Set<String> used = const {}, bool layered = false}) {
  final active = [for (final i in items) if (i.active) i];
  List<Item> ok(bool Function(Item) test) => [for (final i in active) if (test(i)) i];
  String gap(String what, List<Item> all) => all.isEmpty ? 'You have no $what.' : 'All ${all.length} $what are already used this week.';
  final tops = ok((i) => i.slot == Slot.top && (layered ? i.category.id == underLayer : i.category.genres.contains(genre)));
  if (tops.every((i) => used.contains(i.id))) return gap(layered ? 'T-shirts to wear under a layer' : 'tops for a ${genre.name} day', tops);
  if (layered) {
    final layers = ok((i) => i.canLayer);
    if (layers.every((i) => used.contains(i.id))) return gap('shirts marked "can be a layer"', layers);
  }
  final pants = ok((i) => i.slot == Slot.bottom && i.category.genres.contains(genre));
  if (pants.every((i) => used.contains(i.id))) return gap('pants for a ${genre.name} day', pants);
  final shoes = ok((i) => i.slot == Slot.footwear && i.category.genres.contains(genre));
  if (shoes.isEmpty) return 'You have no shoes for a ${genre.name} day.';
  return 'No free pants go with your shoes on a ${genre.name} day: one has to be light and the other dark.';
}


/// The watch for a look: with a dark top the lightest one (silver), with a light or medium top the darkest (black).
/// The top that shows counts: an open layer over a T-shirt. Watches that are not in use are skipped; null when none is left.
Item? watchFor(Look look, Iterable<Item> items) {
  final watches = [for (final i in items) if (i.active && i.slot == Slot.watch) i];
  if (watches.isEmpty) return null;
  final dark = (look.layer ?? look.top).tone == Tone.dark;
  // The tone the user confirmed comes first, the measured lightness decides within it.
  double light(Item i) => (2 - i.tone.index) * 1000 + i.colour.l;
  watches.sort((a, b) => light(a) != light(b) ? light(a).compareTo(light(b)) : a.id.compareTo(b.id));
  return dark ? watches.last : watches.first;
}


// ---------------------------------------------------------------- shades
/// Colours that count as one shade: charcoal is grey, khaki is beige. The first colour word of the description wins, then the name's.
const shadeWords = {
  'black': 'black', 'grey': 'grey', 'gray': 'grey', 'charcoal': 'grey', 'ash': 'grey', 'silver': 'grey', 'slate': 'grey',
  'white': 'white', 'cream': 'white', 'ivory': 'white', 'offwhite': 'white',
  'beige': 'beige', 'biege': 'beige', 'khaki': 'beige', 'tan': 'beige', 'sand': 'beige', 'camel': 'beige', 'fawn': 'beige',
  'brown': 'brown', 'chocolate': 'brown', 'coffee': 'brown', 'rust': 'brown',
  'blue': 'blue', 'denim': 'blue', 'sky': 'blue', 'indigo': 'blue', 'cobalt': 'blue', 'azure': 'blue',
  'navy': 'navy',
  'green': 'green', 'olive': 'green', 'teal': 'green', 'mint': 'green', 'emerald': 'green', 'sage': 'green',
  'red': 'red', 'burgundy': 'red', 'maroon': 'red', 'wine': 'red', 'crimson': 'red',
  'pink': 'pink', 'peach': 'pink', 'rose': 'pink', 'salmon': 'pink',
  'orange': 'orange',
  'yellow': 'yellow', 'mustard': 'yellow',
  'purple': 'purple', 'violet': 'purple', 'lavender': 'purple', 'lilac': 'purple', 'mauve': 'purple',
};
final _shades = Expando<String>();

String shadeOf(Item i) => _shades[i] ??= _findShade(i);

String _findShade(Item i) {
  for (final text in [i.description, i.name]) {
    for (final w in text.toLowerCase().replaceAll('off-white', 'offwhite').split(RegExp('[^a-z]+'))) {
      if (shadeWords[w] case final s?) return s;
    }
  }
  // No colour word: the colour measured on the photo.
  final c = i.colour, chroma = sqrt(c.a * c.a + c.b * c.b), hue = (atan2(c.b, c.a) * 180 / pi) % 360;
  if (chroma < 10) return c.l < 20 ? 'black' : c.l < 85 ? 'grey' : 'white';
  if (hue >= 345 || hue < 20) return c.l > 65 ? 'pink' : 'red';
  if (hue < 75) return chroma > 40 ? 'orange' : c.l < 45 ? 'brown' : 'beige';
  if (hue < 105) return chroma > 30 ? 'yellow' : 'beige';
  if (hue < 220) return 'green';
  if (hue < 290) return c.l < 30 ? 'navy' : 'blue';
  return 'purple';
}

/// Days between two wears of one shade: Monday, then Thursday at the earliest.
const shadeGapDays = 3;

List<Item> shaded(Look x) => [x.top, ?x.layer, x.bottom];
String shadeGroup(Item i) => i.slot == Slot.bottom ? 'pants' : 'tops';

/// Tops (and pants) of one shade: at most twice a week, with at least two whole days in between, also from one week into the
/// next. [week] holds the other days, with the last days of the week before.
String? shadeClash(Look x, DateTime date, Map<DateTime, Look> week) {
  final today = day(date), mine = shaded(x);
  for (final (n, a) in mine.indexed) {
    final s = shadeOf(a), g = shadeGroup(a);
    if (mine.skip(n + 1).any((b) => shadeGroup(b) == g && shadeOf(b) == s)) return 'Two $s $g on one day';
    final days = [
      for (final MapEntry(key: d, value: l) in week.entries)
        if (day(d) != today)
          for (final b in shaded(l))
            if (shadeGroup(b) == g && shadeOf(b) == s) day(d),
    ];
    if (days.where((d) => mondayOf(d) == mondayOf(today)).length >= 2) return 'Already two $s $g this week';
    if (days.any((d) => d.difference(today).inDays.abs() < shadeGapDays)) return '$s $g need two days in between';
  }
  return null;
}

// ---------------------------------------------------------------- shoes
/// The wearing days next to [date]. Sunday is a day off, so Saturday and Monday are in a row.
List<DateTime> daysBeside(DateTime date) {
  final d = day(date);
  return [d.subtract(Duration(days: d.weekday == DateTime.monday ? 2 : 1)), d.add(Duration(days: d.weekday == DateTime.saturday ? 2 : 1))];
}

/// The same shoes never on two wearing days in a row; another pair of the same colour may follow. [week] holds the other days.
String? shoeClash(Look x, DateTime date, Map<DateTime, Look> week) {
  final beside = daysBeside(date);
  return week.entries.any((e) => beside.contains(day(e.key)) && e.value.footwear.id == x.footwear.id) ? 'The same shoes two days in a row' : null;
}

/// Every rule that depends on the other days.
String? weekClash(Look x, DateTime date, Map<DateTime, Look> week) => shadeClash(x, date, week) ?? shoeClash(x, date, week);
