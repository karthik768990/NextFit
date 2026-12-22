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
