import 'dart:math';

import 'package:nextfit/engine/models.dart';
import 'package:nextfit/engine/rules.dart';

final anchor = DateTime.utc(2026, 12, 21);
Category cat(String id) => defaultCategories.firstWhere((c) => c.id == id);
const labs = {Tone.dark: Lab(20, 2, -4), Tone.medium: Lab(52, 3, 10), Tone.light: Lab(85, 1, 6)};
/// Without [colour] the item gets one of 13 shades from its id, spread so the shade rule rarely decides a test that is about something else.
Item item(String id, String c, Tone t, {bool layer = false, bool active = true, Lab? lab, String? colour}) =>
    Item(id: id, name: id, category: cat(c), tone: t, colour: lab ?? labs[t]!, canLayer: layer, needsIroning: cat(c).needsIroning, active: active,
        description: colour ?? _shoeColour(c, t) ?? colours[id.codeUnits.fold(0, (a, b) => a * 31 + b) % colours.length]);
String? _shoeColour(String c, Tone t) => switch (cat(c).slot) {
      Slot.footwear => c == 'slipper' ? 'brown' : const {Tone.light: 'white', Tone.medium: 'grey', Tone.dark: 'black'}[t],
      _ => null,
    };
const colours = ['black', 'grey', 'white', 'beige', 'brown', 'blue', 'navy', 'green', 'red', 'pink', 'orange', 'yellow', 'purple'];
String anyColour(Random r) => colours[r.nextInt(colours.length)];

Tone anyTone(Random r) => Tone.values[r.nextInt(3)];
List<Item> wardrobe(Random r, {int extra = 6}) => [
      for (var i = 0; i < 3 + r.nextInt(extra); i++) item('shirt$i', 'shirt', anyTone(r), layer: r.nextBool(), colour: anyColour(r)),
      for (var i = 0; i < 3 + r.nextInt(extra); i++) item('tee$i', ['tshirt', 'sweatshirt', 'hoodie'][r.nextInt(3)], anyTone(r), colour: anyColour(r)),
      for (var i = 0; i < 3 + r.nextInt(extra); i++) item('jean$i', r.nextBool() ? 'jeans' : 'cargo', anyTone(r), colour: anyColour(r)),
      for (var i = 0; i < 1 + r.nextInt(extra); i++) item('cotton$i', 'cotton_pants', anyTone(r), colour: anyColour(r)),
      item('whiteSneaker', 'sneaker', Tone.light), item('blackSneaker', 'sneaker', Tone.dark), item('slipper', 'slipper', Tone.dark),
    ];
List<DateTime> weekFrom(DateTime m) => [for (var i = 0; i < 6; i++) m.add(Duration(days: i))];

/// The rules once more, written straight from the design and sharing no code with the engine.
String? auditWeek(Map<DateTime, Look> week, DateTime anchorMonday) {
  final used = <String>{};
  for (final MapEntry(key: d, value: x) in week.entries) {
    if (d.weekday == 7) return 'Sunday planned';
    final weekNo = (d.difference(anchorMonday).inDays / 7).floor();
    final classic = (weekNo % 2 == 0) == (d.weekday % 2 == 1);
    final top = x.top.category.id, pants = x.bottom.category.id, shoes = x.footwear.category.id;
    if (x.layer == null && classic && top != 'shirt') return '$d classic without a shirt';
    if (x.layer == null && !classic && !['tshirt', 'sweatshirt', 'hoodie'].contains(top)) return '$d casual with $top';
    if (x.layer != null && (top != 'tshirt' || !x.layer!.canLayer)) return '$d bad layer';
    if (!classic && !['jeans', 'cargo'].contains(pants)) return '$d casual with $pants';
    if (shoes == 'slipper' && !classic) return '$d slipper on a casual day';
    final tones = {x.bottom.tone, x.footwear.tone};
    if (!tones.contains(Tone.medium) && tones.length != 2) return '$d pants and shoes both ${tones.first.name}';
    for (final i in [x.top, x.layer, x.bottom].nonNulls) {
      if (!i.active) return '$d inactive ${i.id}';
      if (!used.add(i.id)) return '$d ${i.id} used twice';
    }
  }
  // Shoes: never one pair on two days in a row, Saturday and Monday included.
  final dates = week.keys.toList()..sort();
  for (var i = 1; i < dates.length; i++) {
    final gap = dates[i].difference(dates[i - 1]).inDays;
    if ((gap == 1 || (gap == 2 && dates[i].weekday == 1)) && week[dates[i]]!.footwear.id == week[dates[i - 1]]!.footwear.id) {
      return '${dates[i]} same shoes as the day before';
    }
  }
  // Shades: per kind (tops, pants) at most two days a week, three days or more apart.
  final seen = <String, List<DateTime>>{};
  for (final MapEntry(key: d, value: x) in week.entries) {
    for (final i in [x.top, x.layer, x.bottom].nonNulls) {
      seen.putIfAbsent('${i.slot == Slot.bottom ? 'pants' : 'tops'} ${shadeOf(i)}', () => []).add(d);
    }
  }
  for (final MapEntry(key: k, value: days) in seen.entries) {
    if (days.length > 2) return '$k on ${days.length} days';
    if (days.length == 2 && days[0].difference(days[1]).inDays.abs() < 3) return '$k on ${days[0]} and ${days[1]}';
  }
  return null;
}
