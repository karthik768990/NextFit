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
    await w.wardrobe();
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
    for (final o in [after['2026-12-31']!, after['2027-01-01']!, after['2027-01-02']!]) {
      expect(o.id, before[o.date]!.id, reason: 'the days that follow the rule stay');
    }
    final all = {for (final i in await w.core.items()) i.id: i};
    final looks = {for (final o in after.values) DateTime.parse(o.date): Core.lookOf(o, all)!};
    for (final e in looks.entries) {
      if (e.key.isAfter(DateTime(2026, 12, 29))) expect(shadeClash(e.value, e.key, {...looks}..remove(e.key)), isNull, reason: '${e.key}');
    }
  });
}
