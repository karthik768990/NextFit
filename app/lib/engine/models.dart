/// Plain data of the outfit engine. No Flutter imports in this folder, so it can be tested on its own.
library;

import 'dart:math';

/// [watch] is not part of the outfit rules: [watchFor] picks it from the top.
enum Slot { top, layer, bottom, footwear, watch }

enum Tone { light, medium, dark }

enum Genre { classic, casual }

enum OutfitStatus { planned, worn, notWorn, flagged }

T byName<T extends Enum>(List<T> values, String? name, T fallback) => values.firstWhere((v) => v.name == name, orElse: () => fallback);

/// A calendar day without a time. Date maths on local DateTimes breaks around clock changes; UTC days do not.
DateTime day(DateTime t) => DateTime.utc(t.year, t.month, t.day);
String dayKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime parseDay(String s) => DateTime.parse('${s}T00:00:00Z');
DateTime mondayOf(DateTime d) => day(d).subtract(Duration(days: d.weekday - 1));

/// Categories are data, not code: adding boots or a new kind of trousers is a new row.
class Category {
  const Category(this.id, this.name, this.slot, this.genres, {this.needsIroning = false});
  final String id, name;
  final Slot slot;
  final Set<Genre> genres;
  final bool needsIroning;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'slot': slot.name, 'genres': [for (final g in genres) g.name], 'needsIroning': needsIroning};
  factory Category.fromJson(Map<String, dynamic> j) => Category(j['id'], j['name'], byName(Slot.values, j['slot'], Slot.top),
      {for (final g in j['genres'] as List) byName(Genre.values, g, Genre.casual)}, needsIroning: j['needsIroning'] ?? false);
}

const _both = {Genre.classic, Genre.casual};
const defaultCategories = [
  Category('shirt', 'Shirt', Slot.top, {Genre.classic}, needsIroning: true),
  Category('tshirt', 'T-shirt', Slot.top, {Genre.casual}),
  Category('sweatshirt', 'Sweatshirt', Slot.top, {Genre.casual}),
  Category('hoodie', 'Hoodie', Slot.top, {Genre.casual}),
  Category('cotton_pants', 'Cotton pants', Slot.bottom, {Genre.classic}, needsIroning: true),
  Category('jeans', 'Jeans', Slot.bottom, _both),
  Category('cargo', 'Cargo pants', Slot.bottom, _both),
  Category('sneaker', 'Sneakers', Slot.footwear, _both),
  Category('slipper', 'Leather slippers', Slot.footwear, {Genre.classic}),
  Category('boots', 'Boots', Slot.footwear, _both),
  Category('shoes', 'Leather shoes', Slot.footwear, {Genre.classic}),
  Category('watch', 'Watch', Slot.watch, _both),
];

/// Lightness and colour as people see them: L 0-100, a green-red, b blue-yellow.
class Lab {
  const Lab(this.l, this.a, this.b);
  final double l, a, b;
  double get chroma => sqrt(a * a + b * b);
  bool get neutral => chroma < 14;
}

class Item {
  const Item({required this.id, required this.name, required this.category, required this.tone, required this.colour, this.canLayer = false, this.needsIroning = false, this.active = true, this.description = ''});
  final String id, name;

  /// The text for the picture, e.g. "a navy button-up shirt". Its colour word decides the item's shade.
  final String description;
  final Category category;
  final Tone tone;
  final Lab colour;
  final bool canLayer, needsIroning, active;
  Slot get slot => category.slot;
}

/// What is worn on one day. [layer] is an open shirt over the top.
class Look {
  const Look(this.top, this.bottom, this.footwear, {this.layer});
  final Item top, bottom, footwear;
  final Item? layer;

  /// Items that may be worn once per week. Footwear is exempt.
  Set<String> get limitedIds => {top.id, bottom.id, ?layer?.id};
  List<Item> get items => [top, ?layer, bottom, footwear];
  List<Item> get toIron => [for (final i in [top, ?layer, bottom]) if (i.needsIroning) i];
  String get key => [top.id, layer?.id ?? '-', bottom.id, footwear.id].join('|');
  bool sameAs(Look o) => key == o.key;
}

class PastOutfit {
  const PastOutfit(this.date, this.look, this.status);
  final DateTime date;
  final Look look;
  final OutfitStatus status;
}
