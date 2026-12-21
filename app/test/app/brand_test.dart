import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nextfit/brand/brand.dart';
import 'package:nextfit/brand/colours.g.dart';
import 'package:nextfit/engine/models.dart';
import 'package:nextfit/engine/rules.dart';
import 'package:nextfit/state/state.dart';

import 'fakes.dart';

void main() {
  final anchor = DateTime.utc(2026, 11, 2);

  test('the logo follows the plan for a year: alternating days, a new first day every week, Sundays off', () {
    for (var d = anchor, week = 0; week < 60; week++) {
      for (var n = 0; n < 7; n++, d = d.add(const Duration(days: 1))) {
        final want = n == 6 ? BrandVariant.dayoff : (week + n).isEven ? BrandVariant.classic : BrandVariant.casual;
        expect(variantFor(d, anchor), want, reason: '$d');
      }
    }
    // By hand, over New Year.
    expect([for (var i = 28; i < 28 + 9; i++) variantFor(DateTime.utc(2026, 12, i), anchor).name],
        ['classic', 'casual', 'classic', 'casual', 'classic', 'casual', 'dayoff', 'casual', 'classic']);
  });

  test('every variant has its colours and its files', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(brandColours.keys, [for (final v in BrandVariant.values) v.name]);
    for (final v in BrandVariant.values) {
      for (final file in [v.mark, v.lockup, wordmark]) {
        expect(await rootBundle.loadString(file), startsWith('<svg'));
      }
    }
  });

  Future<World> planned(DateTime until) async {
    final w = World(DateTime(2026, 12, 27, 1));
    await w.wardrobe();
    await w.db.write('setupDone', 'yes');
    await w.until(until);
    return w;
  }

  test('the widget says today until 7 PM and tomorrow after it', () async {
    final w = await planned(DateTime(2026, 12, 28, 8));
    addTearDown(w.close);
    final d = w.phone.days, first = await w.core.anchor();
    expect(d.length, greaterThan(55));
    for (final e in d.entries) {
      expect(e.value.logo, variantFor(parseDay(e.key), first));
    }
    final genre = d['2026-12-28']!.logo == BrandVariant.classic ? 'Classic' : 'Casual', other = genre == 'Classic' ? 'Casual' : 'Classic';
    expect(d['2026-12-28']!.day, matches('^Today · $genre: .+, .+, .+'));
    expect(d['2026-12-28']!.evening, matches('^Tomorrow · $other: .+, .+, .+'));
    expect(d['2027-01-02']!.evening, 'Tomorrow · Day off');
    expect((d['2027-01-03']!.logo, d['2027-01-03']!.day), (BrandVariant.dayoff, 'Day off'));
    expect(d['2027-01-03']!.evening, 'Day off', reason: 'next week is not planned yet');
    expect(d['2027-01-05']!.day, matches(r'^Today · (Classic|Casual)$'));

    // A change of plan reaches the widget.
    await w.core.thumbs('2026-12-28', false);
    final before = w.phone.days['2026-12-28']!.day;
    await w.core.flag('2026-12-28');
    expect(w.phone.days['2026-12-28']!.day, isNot(before));
    expect(w.phone.icon, true);
    await w.db.write('iconFollowsDay', 'no');
    await w.core.refresh();
    expect(w.phone.icon, false);
  });

  test('a message has the logo of the day on which it is shown', () async {
    final w = await planned(DateTime(2026, 12, 28, 8));
    addTearDown(w.close);
    final first = await w.core.anchor(), evening = w.phone.scheduled.where((m) => m.id == 122800).single;
    expect(evening.logo, variantFor(DateTime.utc(2026, 12, 28), first));
    for (final m in w.phone.scheduled) {
      expect(m.logo, variantFor(day(m.at), first), reason: '${m.at}');
    }
    final night = w.phone.scheduled.where((m) => m.ironing != null && m.at.hour < 2);
    expect(night, isNotEmpty);
  });

  testWidgets('the logo changes at midnight while the app is open, and with the settings', (t) async {
    final w = World(DateTime(2026, 12, 28, 23, 58));
    await t.runAsync(w.core.firstStart); // this Monday is classic
    final c = ProviderContainer(overrides: [coreProvider.overrideWithValue(w.core)]);
    final seen = <BrandVariant>[];
    c.listen(brandProvider, (_, x) => x.hasValue && !x.isLoading ? seen.add(x.requireValue) : null, fireImmediately: true);
    Future<void> rest() async {
      for (var i = 0; i < 15; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 1)); // Riverpod waits for the next tick of the test clock
      }
    }

    await rest();
    expect(seen.last, BrandVariant.classic);
    w.time = DateTime(2026, 12, 28, 23, 59, 30);
    await t.pump(const Duration(seconds: 90));
    await rest();
    expect(seen.last, BrandVariant.classic, reason: 'half a minute to go');
    w.time = DateTime(2026, 12, 29);
    await t.pump(const Duration(seconds: 35));
    await rest();
    expect(seen.last, BrandVariant.casual);
    await t.runAsync(() => w.core.startWith(Genre.casual));
    await rest();
    expect(seen.last, BrandVariant.classic);
    c.dispose();
    await t.runAsync(w.close);
  });

  testWidgets('the header and the start screen show the logo of the day', (t) async {
    for (final v in BrandVariant.values) {
      await t.pumpWidget(ProviderScope(
          key: UniqueKey(), overrides: [brandProvider.overrideWith((_) => v)],
          child: MaterialApp(home: BrandIntro(child: Scaffold(appBar: AppBar(title: const BrandTitle()))))));
      await t.pump();
      List<String> files() => [for (final s in t.widgetList<SvgPicture>(find.byType(SvgPicture))) (s.bytesLoader as SvgAssetLoader).assetName];
      expect(files(), containsAll([v.mark, wordmark, v.lockup]));
      final box = t.widget<Container>(find.ancestor(of: find.byWidgetPredicate((x) => x is SvgPicture && (x.bytesLoader as SvgAssetLoader).assetName == v.mark), matching: find.byType(Container)).first);
      expect((box.decoration! as BoxDecoration).color, v.background);
      await t.pump(const Duration(milliseconds: 601));
      await t.pump();
      expect(files(), isNot(contains(v.lockup)), reason: 'gone after 0.6 seconds');
    }
  });

  testWidgets('no start screen when animations are off', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pumpWidget(ProviderScope(overrides: [brandProvider.overrideWith((_) => BrandVariant.casual)], child: const MaterialApp(home: BrandIntro(child: Text('app')))));
    await t.pump();
    expect(find.byType(SvgPicture), findsNothing);
    expect(find.text('app'), findsOneWidget);
  });
}
