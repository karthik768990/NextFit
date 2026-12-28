import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart' show sha256;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nextfit/brand/brand.dart';
import 'package:nextfit/data/db.dart';
import 'package:nextfit/engine/models.dart';
import 'package:nextfit/engine/rules.dart';
import 'package:nextfit/main.dart';
import 'package:nextfit/screens/common.dart';
import 'package:nextfit/services/ports.dart' show AppRelease;
import 'package:nextfit/services/update.dart';
import 'package:nextfit/state/state.dart';

import 'fakes.dart';

/// SHOTS=folder saves a picture of every screen. PICS=folder holds pictures to use instead of blanks (item id or "me" as the name).
final shots = Platform.environment['SHOTS'], pics = Platform.environment['PICS'];

Future<void> fonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  for (final (family, files) in [('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']), ('MaterialIcons', ['MaterialIcons-Regular.otf']), ('Outfit', ['Outfit.ttf'])]) {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(File(family == 'Outfit' ? 'assets/fonts/$f' : '$dir/$f').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await l.load();
  }
}

extension on WidgetTester {
  /// The database works outside the test clock, so give it real time between frames.
  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await runAsync(() => Future.delayed(const Duration(milliseconds: 25)));
      await pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> shot(String name) async {
    if (shots == null) return;
    await runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await pump();
    final b = firstRenderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
    await runAsync(() async {
      final i = await b.toImage(pixelRatio: 1.5), d = await i.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  }

  Future<World> start(DateTime time, {bool seen = true, bool plan = true, Size size = const Size(390, 844), double text = 1, String? look = 'light', Updater Function(World)? updater}) async {
    view
      ..physicalSize = size * 3
      ..devicePixelRatio = 3
      // Status bar and gesture bar, as on a phone.
      ..padding = const FakeViewPadding(top: 156, bottom: 72)
      ..viewPadding = const FakeViewPadding(top: 156, bottom: 72);
    platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(view.reset);
    addTearDown(platformDispatcher.clearTextScaleFactorTestValue);
    final w = World(DateTime(2026, 12, 27, 1));
    await runAsync(() async {
      await w.wardrobe();
      if (look != null) await w.db.write('lookOnce', onceKey(ThemeMode.values.byName(look), time));
      if (seen) await w.db.write('setupSeen', 'yes');
      if (plan) {
        await w.db.write('setupDone', 'yes');
        await w.until(time);
      }
      if (pics != null) {
        for (final r in await w.db.select(w.db.items).get()) {
          final f = File('$pics/${r.id}.png');
          if (f.existsSync()) await (w.db.update(w.db.items)..where((i) => i.id.equals(r.id))).write(ItemsCompanion(cutoutPath: Value(f.path)));
        }
      }
      w.time = time;
    });
    await pumpWidget(RepaintBoundary(
        key: const Key('shot'),
        child: ProviderScope(overrides: [coreProvider.overrideWithValue(w.core), filesProvider.overrideWithValue(w.files), syncProvider.overrideWithValue(() async => null),
            if (updater != null) updaterProvider.overrideWithValue(() async => updater(w))], child: const NextFit())));
    await settle();
    return w;
  }

  Future<void> end(World w) async {
    await pumpWidget(const SizedBox());
    await pump(const Duration(seconds: 10));
    await runAsync(w.close);
  }

  Future<void> tab(String name) async {
    await tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(name)));
    await settle();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(fonts);

  testWidgets('setup comes first and leads to the wardrobe', (t) async {
    final w = await t.start(DateTime(2026, 12, 27, 1), seen: false, plan: false);
    expect(find.text('Set up NextFit'), findsOneWidget);
    await t.shot('1_setup');
    await t.scrollUntilVisible(find.text('Continue to my wardrobe'), 200, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Continue to my wardrobe')); // the whole button, not just its edge
    await t.settle();
    await t.tap(find.text('Continue to my wardrobe'));
    await t.settle();
    expect(find.text('Your week is not planned yet'), findsNothing, reason: 'Sunday 1 AM is still a day off');
    expect(find.byType(NavigationBar), findsOneWidget);
    await t.end(w);
  });

  testWidgets('home, week, wardrobe and history', (t) async {
    final w = await t.start(DateTime(2026, 12, 31, 8)); // Thursday, a classic day
    expect(t.getSize(find.byType(NavigationBar)).height, 68, reason: 'no empty strip from the status bar');
    expect(find.text('Today'), findsOneWidget);
    expect(find.textContaining('Iron'), findsWidgets);
    await t.shot('2_home_item_photos');
    if (pics != null) {
      await t.runAsync(() => (w.db.update(w.db.outfits)).write(OutfitsCompanion(renderPath: Value('$pics/me.png'), thumbPath: Value('$pics/me.png'), renderStatus: const Value('done'))));
      await t.settle();
      await t.shot('3_home_picture');
    }
    await t.tab('Week');
    expect(find.text('Today, Thursday'), findsOneWidget, reason: 'the week opens on today');
    await t.shot('4_week');
    await t.drag(find.byType(PageView), const Offset(-300, 0));
    await t.settle();
    expect(find.text('Friday'), findsOneWidget, reason: 'swiping goes to the next day');
    await t.tap(find.text('Mon'));
    await t.settle();
    expect(find.text('Monday'), findsOneWidget, reason: 'a day dot jumps to its day');
    await t.tab('Wardrobe');
    expect(find.text('Tops (8)'), findsOneWidget);
    await t.shot('5_wardrobe');
    await t.tap(find.text('Pants'));
    await t.settle();
    expect(find.text('Tops (8)'), findsNothing, reason: 'a tab shows only its type');
    expect(find.textContaining('shirt'), findsNothing);
    await t.shot('5b_wardrobe_pants');
    await t.tap(find.text('chino0'));
    await t.settle();
    await t.scrollUntilVisible(find.text('Fit'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Slim'), findsOneWidget, reason: 'pants have a fit');
    await t.shot('6b_item_pants');
    await t.pageBack();
    await t.settle();
    await t.tap(find.text('All'));
    await t.settle();
    await t.tap(find.text('shirt0'));
    await t.settle();
    expect(find.text('Edit item'), findsOneWidget);
    await t.shot('6_item');
    await t.pageBack();
    await t.settle();
    await t.tab('History');
    expect(find.textContaining('28 Dec'), findsOneWidget);
    await t.shot('7_history');
    await t.end(w);
  });

  testWidgets('Done, Not this one and swapping from the screen', (t) async {
    final w = await t.start(DateTime(2026, 12, 31, 8));
    final before = await t.runAsync(() => w.core.outfitOn('2026-12-31'));
    await t.scrollUntilVisible(find.text('Done'), 200);
    await t.tap(find.text('Done'));
    await t.settle();
    expect(find.text('Ironing is done'), findsOneWidget);
    await t.scrollUntilVisible(find.byIcon(Icons.swap_horiz).last, 200);
    await t.tap(find.byIcon(Icons.swap_horiz).at(1));
    await t.settle();
    expect(find.textContaining('Instead of'), findsOneWidget);
    await t.shot('8_swap');
    await t.tapAt(const Offset(200, 60));
    await t.settle();
    await t.scrollUntilVisible(find.text('Not this one'), 200);
    await t.tap(find.text('Not this one'));
    await t.settle();
    final after = await t.runAsync(() => w.core.outfitOn('2026-12-31'));
    expect(after!.id, isNot(before!.id));
    await t.end(w);
  });

  testWidgets('tapping an item of the outfit opens it, on Today and from the Week', (t) async {
    final w = await t.start(DateTime(2026, 12, 31, 8));
    final o = (await t.runAsync(() => w.core.outfitOn('2026-12-31')))!;
    final bottom = (await t.runAsync(() => (w.db.select(w.db.items)..where((x) => x.id.equals(o.bottomId))).getSingle()))!;
    await t.scrollUntilVisible(find.text(bottom.name), 200);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -250)); // out from under the navigation bar
    await t.settle();
    await t.tap(find.text(bottom.name));
    await t.settle();
    expect(find.text('Edit item'), findsOneWidget);
    expect(find.widgetWithText(TextField, bottom.name), findsOneWidget);
    await t.pageBack();
    await t.settle();
    await t.tab('Week');
    await t.tap(find.text('Today, Thursday'));
    await t.settle();
    await t.scrollUntilVisible(find.text(bottom.name).last, 200, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text(bottom.name).last);
    await t.settle();
    expect(find.text('Edit item'), findsOneWidget);
    await t.end(w);
  });

  testWidgets('Plan the week again on the Week asks first, then gives the coming days new outfits', (t) async {
    final w = await t.start(DateTime(2026, 12, 29, 9)); // Tuesday
    final before = await t.runAsync(() async => [for (final o in await w.core.weekOutfits(DateTime.utc(2026, 12, 28))) o.id]);
    await t.tab('Week');
    await t.scrollUntilVisible(find.text('Plan the week again'), 200, scrollable: find.byType(Scrollable).last);
    await t.drag(find.byType(Scrollable).last, const Offset(0, -250)); // out from under the navigation bar
    await t.settle();
    await t.shot('20_replan_button');
    await t.tap(find.text('Plan the week again'));
    await t.settle();
    expect(find.textContaining('Today stays as it is'), findsOneWidget);
    await t.shot('20_replan_ask');
    await t.tap(find.text('Cancel'));
    await t.settle();
    expect(await t.runAsync(() async => [for (final o in await w.core.weekOutfits(DateTime.utc(2026, 12, 28))) o.id]), before);
    await t.tap(find.text('Plan the week again'));
    await t.settle();
    await t.tap(find.text('Plan again'));
    await t.settle();
    expect(find.textContaining('New outfits are planned'), findsOneWidget);
    final after = await t.runAsync(() async => [for (final o in await w.core.weekOutfits(DateTime.utc(2026, 12, 28))) o.id]);
    expect(after!.take(2), before!.take(2), reason: 'Monday and today stay');
    expect(after.skip(2).toSet().intersection(before.skip(2).toSet()), isEmpty);
    await t.end(w);
  });

  testWidgets('from 7 PM on Home shows tomorrow; Sunday is a day off', (t) async {
    var w = await t.start(DateTime(2026, 12, 29, 19));
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(find.textContaining('30 Dec'), findsOneWidget);
    await t.end(w);
    w = await t.start(DateTime(2027, 1, 2, 20));
    expect(find.text('It is your day off'), findsOneWidget);
    await t.shot('9_day_off');
    await t.end(w);
  });

  testWidgets('away: Home says until when, Week says Away, and I\'m back plans the days again', (t) async {
    final w = await t.start(DateTime(2026, 12, 29, 8));
    await w.core.setAway(DateTime(2026, 12, 29), DateTime(2026, 12, 31));
    await t.settle();
    expect(find.textContaining('You are away until'), findsOneWidget);
    expect(find.text('You are away'), findsOneWidget);
    await t.shot('17_away');
    await t.tab('Week');
    for (final d in ['Tue', 'Wed', 'Thu']) {
      await t.tap(find.text(d));
      await t.settle();
      expect(find.text('Away'), findsOneWidget, reason: '$d is away');
    }
    await t.tap(find.text('Fri'));
    await t.settle();
    expect(find.text('Away'), findsNothing);
    await t.tab('Home');
    await t.tap(find.text("I'm back"));
    await t.settle();
    expect(find.textContaining('You are away'), findsNothing);
    expect((await w.core.weekOutfits(DateTime.utc(2026, 12, 28))).length, 6);
    await t.end(w);
  });

  testWidgets('settings on a narrow phone with large text', (t) async {
    final w = await t.start(DateTime(2026, 12, 31, 8), size: const Size(340, 680), text: 1.3, look: 'dark');
    await t.pump(const Duration(seconds: 2));
    await t.shot('12_dark_narrow_home');
    await t.tab('Week');
    await t.tab('Wardrobe');
    await t.tab('History');
    await t.tap(find.byTooltip('Settings'));
    await t.settle();
    await t.scrollUntilVisible(find.text('Planning'), 200, scrollable: find.byType(Scrollable).first);
    await t.shot('10_settings');
    await t.scrollUntilVisible(find.textContaining('Reset what'), 200, scrollable: find.byType(Scrollable).first);
    await t.shot('11_settings_end');
    await t.end(w);
  });

  testWidgets('the sun and moon icon switches the theme and remembers it', (t) async {
    final w = await t.start(DateTime(2026, 12, 31, 8));
    Brightness now() => Theme.of(t.element(find.byType(NavigationBar))).brightness;
    expect(now(), Brightness.light);
    await t.tap(find.byTooltip('Switch to dark'));
    await t.settle();
    await t.pump(const Duration(seconds: 1));
    expect(now(), Brightness.dark);
    expect(await t.runAsync(() => w.db.read('lookOnce')), 'dark|2026-12-28');
    await t.shot('13_dark_home');
    await t.tap(find.byTooltip('Switch to light'));
    await t.settle();
    await t.pump(const Duration(seconds: 1));
    expect(now(), Brightness.light);
    await t.end(w);
  });

  testWidgets('light and dark take turns every week, and the icon holds for one week', (t) async {
    final w = await t.start(DateTime(2026, 12, 31, 8), look: null); // the week after a light one
    Brightness now() => Theme.of(t.element(find.byType(NavigationBar))).brightness;
    Future<void> at(DateTime time) async {
      w.time = time;
      ProviderScope.containerOf(t.element(find.byType(NavigationBar))).invalidate(homeProvider);
      await t.settle();
      await t.pump(const Duration(seconds: 1));
    }

    expect(now(), Brightness.dark);
    await t.tap(find.byTooltip('Switch to light'));
    await at(w.time);
    expect(now(), Brightness.light);
    await at(DateTime(2027, 1, 3, 20)); // Sunday evening belongs to the next week: light by itself
    expect(now(), Brightness.light);
    await at(DateTime(2027, 1, 11, 9));
    expect(now(), Brightness.dark, reason: 'the press on the icon is over');
    await t.end(w);
  });

  test('a classic start is light, a casual start is dark, also over New Year', () {
    final anchor = DateTime.utc(2026, 12, 21); // this Monday is classic
    for (var d = DateTime.utc(2025, 1, 6); d.year < 2032; d = d.add(const Duration(days: 7))) {
      expect(weekLook(d, anchor), genreOf(d, anchor) == Genre.classic ? ThemeMode.light : ThemeMode.dark);
      expect(weekLook(d.add(const Duration(days: 6)), anchor), weekLook(d, anchor));
      expect(weekLook(d.add(const Duration(days: 7)), anchor), isNot(weekLook(d, anchor)));
    }
  });

  testWidgets('changing the first kind of day changes light and dark with it', (t) async {
    final w = await t.start(DateTime(2026, 12, 28, 8), look: null);
    Brightness now() => Theme.of(t.element(find.byType(NavigationBar))).brightness;
    expect(now(), Brightness.dark);
    await t.runAsync(() => w.core.startWith(Genre.classic));
    await t.settle();
    await t.pump(const Duration(seconds: 1));
    expect(now(), Brightness.light);
    await t.end(w);
  });

  testWidgets('asks for the background permissions once, then keeps a notice until they are given', (t) async {
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    final given = <int>{}, asked = <int>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      if (c.method == 'checkPermissionStatus') return given.contains(c.arguments) ? 1 : 0;
      if (c.method != 'requestPermissions') return null;
      asked.addAll((c.arguments as List).cast<int>());
      given.addAll(asked);
      return {for (final p in c.arguments as List) p: 1};
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    // Exact alarms: Android itself knows, permission_handler says "denied" for ever on Android 13 and newer.
    const alarms = MethodChannel('dexterous.com/flutter/local_notifications');
    var exact = false;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(alarms, (c) async => switch (c.method) {
          'canScheduleExactNotifications' => exact,
          'requestExactAlarmsPermission' => exact = true,
          _ => null,
        });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(alarms, null));
    final w = await t.start(DateTime(2026, 12, 31, 8));
    expect(find.text('Let NextFit work in the background'), findsOneWidget);
    await t.shot('14_background');
    await t.tap(find.text('Not now'));
    await t.settle();
    expect(asked, isEmpty);
    expect(await t.runAsync(() => w.db.read('backgroundAsked')), 'yes');
    expect(find.textContaining('may not run in the background'), findsOneWidget);
    await t.shot('15_background_notice');
    await t.tap(find.text('Allow'));
    await t.settle();
    expect(asked.length, 2, reason: 'exact alarms are asked in another way');
    expect(exact, isTrue);
    expect(find.textContaining('may not run in the background'), findsNothing);
    await t.end(w);
  });

  testWidgets('a link shared from a shop app asks for a screenshot, with the product name ready', (t) async {
    const channel = MethodChannel('nextfit/share');
    var link = <String, String>{'text': 'Check out Peter England Men Solid Casual Light Blue Shirt on Flipkart for ₹899 https://dl.flipkart.com/s/xyz'};
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      final once = link;
      link = {};
      return once.isEmpty ? null : once;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final w = await t.start(DateTime(2026, 12, 31, 8));
    expect(find.text('Add from a shop'), findsOneWidget);
    expect(find.text('Peter England Men Solid Casual Light Blue Shirt'), findsOneWidget);
    expect(find.text('Choose the screenshot'), findsOneWidget);
    await t.shot('16_shop_link');
    await t.tap(find.text('Not now'));
    await t.settle();
    expect(find.text('Add from a shop'), findsNothing);
    await t.end(w);
  });

  testWidgets('a new version: notice on Home, then download and Android\'s installer', (t) async {
    final apk = utf8.encode('PK new');
    final phone = FakeInstaller(10, allow: false);
    final w = await t.start(DateTime(2026, 12, 31, 8), updater: (w) {
      w.server
        ..release = AppRelease('1.6.1', 11, sha256.convert(apk).toString(), apk.length, 'Share links from shops.')
        ..apk = apk;
      return Updater(w.server, w.db, w.files, phone, clock: () => w.time);
    });
    // Opening the app checks the server.
    for (var i = 0; i < 4; i++) {
      await t.settle();
    }
    expect(find.text('NextFit 1.6.1 is ready.'), findsOneWidget);
    await t.shot('17_update_notice');
    await t.tap(find.widgetWithText(FilledButton, 'Update').first);
    await t.settle();
    expect(find.text('Share links from shops.'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Update')));
    await t.settle();
    expect(find.textContaining('Allow from this source'), findsOneWidget, reason: 'permission first');
    await t.shot('18_update_permission');
    await t.tap(find.text('Open settings'));
    await t.settle();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed); // back from Android's settings
    for (var i = 0; i < 3; i++) {
      await t.settle();
    }
    expect(phone.installed, hasLength(1));
    expect(find.textContaining('NextFit closes for a moment'), findsOneWidget);
    await t.shot('19_update_confirm');
    await t.end(w);
  });

  testWidgets('every kind of day by light and by night', (t) async {
    for (final (name, time) in [('classic', DateTime(2026, 12, 31, 8)), ('casual', DateTime(2026, 12, 30, 8)), ('rest', DateTime(2027, 1, 2, 20))]) {
      for (final look in ['light', 'dark']) {
        final w = await t.start(time, look: look);
        await t.settle();
        await t.pump(const Duration(seconds: 1));
        await t.shot('look_${name}_$look');
        await t.end(w);
      }
    }
  });

  testWidgets('start screen and Home with each logo', (t) async {
    for (final (v, time) in [(BrandVariant.classic, DateTime(2026, 12, 31, 8)), (BrandVariant.casual, DateTime(2026, 12, 30, 8)), (BrandVariant.dayoff, DateTime(2027, 1, 3, 12))]) {
      final w = await t.start(time, look: 'light');
      final logo = find.descendant(of: find.byType(BrandTitle), matching: find.byType(SvgPicture)).first;
      expect((t.widget<SvgPicture>(logo).bytesLoader as SvgAssetLoader).assetName, v.mark);
      await t.shot('brand_home_${v.name}');
      await t.end(w);
      await t.pumpWidget(RepaintBoundary(
          key: const Key('shot'), child: ProviderScope(overrides: [brandProvider.overrideWith((_) => v)], child: const MaterialApp(debugShowCheckedModeBanner: false, home: BrandIntro(child: SizedBox())))));
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 300));
      await t.shot('brand_start_${v.name}');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('clothes land one after the other, and nothing moves when animations are off', (t) async {
    final w = await t.start(DateTime(2026, 12, 31, 8));
    await t.tab('Home');
    await t.tap(find.text('Wardrobe'));
    double seen(String day) => t.widget<FadeTransition>(find.ancestor(of: find.text(day), matching: find.byType(FadeTransition)).first).opacity.value;
    await t.pump();
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
    await t.pump(const Duration(milliseconds: 16));
    final shares = <double>[];
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 60));
      if (i == 3) {
        expect(seen('shirt0'), greaterThan(seen('shirt3')));
      }
      shares.add(seen('shirt3'));
    }
    expect(shares.last, 1);
    expect(shares, [...shares]..sort());
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.tab('Home');
    await t.tab('Wardrobe');
    expect(t.hasRunningAnimations, false);
    await t.end(w);
  });

  test('dates are written the same everywhere', () => expect(longDay(DateTime.utc(2026, 12, 28)), 'Monday, 28 Dec'));
}
