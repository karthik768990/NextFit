import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:nextfit/data/db.dart';
import 'package:nextfit/engine/rules.dart';
import 'package:nextfit/services/core.dart';

import 'fakes.dart';

// Sunday 27 December 2026.
DateTime at(int d, int h) => d > 31 ? DateTime(2027, 1, d - 31, h) : DateTime(2026, 12, d, h);
final monday = DateTime.utc(2026, 12, 28);

void main() {
  test('a week planned before the shade rule is put right from tomorrow on; today stays', () async {
    final w = World(at(27, 1));
    addTearDown(w.close);
    await w.wardrobe(secondWhite: true);
    await w.db.write('setupDone', 'yes');
    await w.until(at(27, 4));
    final before = {for (final o in await w.core.weekOutfits(monday)) o.date: o};
    expect(before.length, 6);

    // As an older version could plan it: Tuesday's and Wednesday's pants in one shade.
    final tue = before['2026-12-29']!, wed = before['2026-12-30']!;
    final shade = (await (w.db.select(w.db.items)..where((i) => i.id.equals(tue.bottomId))).getSingle()).description;
    await (w.db.update(w.db.items)..where((i) => i.id.equals(wed.bottomId))).write(ItemsCompanion(description: Value(shade)));

    w.time = at(29, 9); // Tuesday morning
    await w.core.tick();
    final after = {for (final o in await w.core.weekOutfits(monday)) o.date: o};
    expect(after['2026-12-29']!.id, tue.id, reason: 'today is kept');
    expect(after['2026-12-30']!.id, isNot(wed.id), reason: 'Wednesday breaks the rule and is planned again');
    expect(after.length, 6);
    // Thursday may move too, when Wednesday needs the shoes it had. The later days stay.
    for (final o in [after['2027-01-01']!, after['2027-01-02']!]) {
      expect(o.id, before[o.date]!.id, reason: 'the days that follow the rule stay');
    }
    final all = {for (final i in await w.core.items()) i.id: i};
    final looks = {for (final o in after.values) DateTime.parse(o.date): Core.lookOf(o, all)!};
    for (final e in looks.entries) {
      if (e.key.isAfter(DateTime(2026, 12, 29))) expect(weekClash(e.value, e.key, {...looks}..remove(e.key)), isNull, reason: '${e.key}');
    }
  });

  test('a shade worn on Saturday is not planned again on Monday', () async {
    final w = World(at(27, 1));
    addTearDown(w.close);
    await w.wardrobe();
    await w.db.write('setupDone', 'yes');
    await w.until(at(27, 4));
    w.time = at(34, 4); // the next Sunday: the coming week is planned
    await w.core.tick();
    final nextMonday = monday.add(const Duration(days: 7));
    Future<String> pants(String date) async {
      final o = (await w.core.outfitOn(date))!;
      return shadeOf((await w.core.items()).firstWhere((i) => i.id == o.bottomId));
    }

    expect(await pants('2027-01-04'), isNot(await pants('2027-01-02')));

    // As version 1.6.4 could plan it: Saturday's pants in the shade of Monday's.
    final sat = (await w.core.outfitOn('2027-01-02'))!, mon = (await w.core.outfitOn('2027-01-04'))!;
    final shade = (await (w.db.select(w.db.items)..where((i) => i.id.equals(mon.bottomId))).getSingle()).description;
    await (w.db.update(w.db.items)..where((i) => i.id.equals(sat.bottomId))).write(ItemsCompanion(description: Value(shade)));
    await w.core.tick();
    expect((await w.core.outfitOn('2027-01-04'))!.id, isNot(mon.id), reason: 'Monday is planned again');
    expect((await w.core.weekOutfits(nextMonday)).length, 6);
    expect(await pants('2027-01-04'), isNot(await pants('2027-01-02')));
  });
}
