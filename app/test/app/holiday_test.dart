import 'package:flutter_test/flutter_test.dart';
import 'package:nextfit/engine/models.dart';
import 'package:nextfit/services/core.dart';

import 'fakes.dart';

// Sunday 27 December 2026.
DateTime at(int d, int h) => d > 31 ? DateTime(2027, 1, d - 31, h) : DateTime(2026, 12, d, h);
final monday = DateTime.utc(2026, 12, 28);

Future<World> ready() async {
  final w = World(at(27, 1));
  addTearDown(w.close);
  await w.wardrobe();
  await w.db.write('setupDone', 'yes');
  await w.core.refresh();
  return w;
}

void main() {
  test('away Tuesday to Thursday: no outfits, no ironing and no messages for those days; the week goes on after', () async {
    final w = await ready();
    await w.core.setAway(at(29, 0), at(31, 0));
    await w.until(at(34, 2)); // Sunday 3 January

    final dates = [for (final o in await w.db.select(w.db.outfits).get()) o.date]..sort();
    expect(dates, ['2026-12-28', '2027-01-01', '2027-01-02']);
    expect([for (final t in await w.db.select(w.db.ironingTasks).get()) if (t.outfitDate.compareTo('2026-12-29') >= 0 && t.outfitDate.compareTo('2026-12-31') <= 0) t], isEmpty);
    final evenings = [for (final m in w.shown) if (m.ironing == null) m.at.day];
    expect(evenings, [27, 31, 1, 2], reason: 'the evenings before an away day stay quiet');
    expect(w.shown.where((m) => m.ironing != null).every((m) => !['2026-12-29', '2026-12-30', '2026-12-31'].contains(m.ironing)), true);
    expect(await w.core.away(), isNull, reason: 'forgotten once it is over');
    expect(await w.db.read('away'), isNull);
  });

  test('a holiday set after planning frees its clothes; "I\'m back" plans the rest of the week', () async {
    final w = await ready();
    await w.until(at(27, 4));
    expect((await w.core.weekOutfits(monday)).length, 6);
    await w.core.setAway(at(29, 0), at(30, 0));
    expect([for (final o in await w.core.weekOutfits(monday)) o.date], ['2026-12-28', '2026-12-31', '2027-01-01', '2027-01-02']);
    expect((await w.core.used(monday)).length, 4 * 2, reason: 'two days of clothes are free again');

    final texts = await w.core.days();
    expect(texts['2026-12-29']!.day, 'Away');
    expect(texts['2026-12-28']!.evening, 'Tomorrow · Away');

    w.time = at(29, 10);
    await w.core.back();
    expect(await w.core.away(), isNull);
    expect((await w.core.weekOutfits(monday)).length, 6, reason: 'Tuesday and Wednesday are planned again');
  });

  test('a holiday that is already over, or ends before it starts, is refused', () async {
    final w = await ready();
    expect(() => w.core.setAway(at(20, 0), at(22, 0)), throwsFormatException);
    expect(() => w.core.setAway(at(30, 0), at(29, 0)), throwsFormatException);
    expect(await w.core.away(), isNull);
  });

  test('the watch is named with the outfit: silver with a dark top, black with a light one', () async {
    final w = await ready();
    await w.add('Silver watch', 'watch', Tone.light);
    await w.add('Black watch', 'watch', Tone.dark);
    await w.until(at(27, 4));
    final all = {for (final i in await w.core.items()) i.id: i};
    for (final o in await w.core.weekOutfits(monday)) {
      final look = Core.lookOf(o, all)!, dark = (look.layer ?? look.top).tone == Tone.dark;
      expect(Core.names(look, all.values), endsWith(dark ? 'Silver watch' : 'Black watch'), reason: o.date);
    }
    expect((await w.core.days())['2026-12-28']!.day, contains('watch'));
  });
}
