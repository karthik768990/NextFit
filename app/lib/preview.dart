import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/wasm.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/wasm.dart' show InMemoryFileSystem, WasmSqlite3;

import 'data/db.dart';
import 'engine/models.dart';
import 'main.dart';
import 'services/core.dart';
import 'services/ports.dart';
import 'state/state.dart';

/// The real screens in a browser, with sample clothes and no server. Only for working on the look: see app/preview.sh.
/// Nothing here is part of the installed app.
class _NoPhone implements Phone {
  @override
  Future<void> schedule(List<Message> messages) async {}
  @override
  Future<void> wakeAt(DateTime time) async {}
  @override
  Future<void> syncSoon() async {}
  @override
  Future<void> showDays(Map<String, DayText> days, {required bool icon}) async {}
}

const _clothes = [
  ('shirt0', 'White shirt', 'shirt', Tone.light), ('shirt1', 'Blue shirt', 'shirt', Tone.medium), ('shirt2', 'Light blue checked shirt', 'shirt', Tone.light), ('shirt3', 'Red checked shirt', 'shirt', Tone.dark),
  ('tee0', 'White t-shirt', 'tshirt', Tone.light), ('tee1', 'Charcoal t-shirt', 'tshirt', Tone.dark), ('tee2', 'Printed t-shirt', 'tshirt', Tone.dark), ('tee3', 'White hoodie', 'hoodie', Tone.light),
  ('jean0', 'Black jeans', 'jeans', Tone.dark), ('jean1', 'Olive cargos', 'cargo', Tone.medium), ('jean2', 'Light blue jeans', 'jeans', Tone.light), ('jean3', 'Dark blue jeans', 'jeans', Tone.dark),
  ('chino0', 'Navy trousers', 'cotton_pants', Tone.dark), ('chino1', 'Charcoal trousers', 'cotton_pants', Tone.dark), ('chino2', 'Tan trousers', 'cotton_pants', Tone.medium), ('chino3', 'Beige trousers', 'cotton_pants', Tone.light),
  ('white', 'White sneakers', 'sneaker', Tone.light), ('black', 'Black sneakers', 'sneaker', Tone.dark), ('slipper', 'Leather slippers', 'slipper', Tone.dark),
];

late DateTime _now;

Future<Core> _sample() async {
  final sqlite = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
  sqlite.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
  final core = Core(AppDb(WasmDatabase.inMemory(sqlite)), _NoPhone(), clock: () => _now), real = DateTime.now();
  _now = DateTime(real.year, real.month, real.day - real.weekday - 6, 9); // Monday of last week, so that History has something
  await core.firstStart();
  for (final (id, name, cat, tone) in _clothes) {
    final c = defaultCategories.firstWhere((x) => x.id == cat);
    await core.db.into(core.db.items).insert(ItemsCompanion.insert(
        id: id, categoryId: cat, name: name, photoPath: 'sample/$id.png', cutoutPath: Value('sample/$id.png'), tone: tone.name, needsIroning: Value(c.needsIroning), canLayer: Value(cat == 'shirt'),
        labL: Value({Tone.dark: 20.0, Tone.medium: 50.0, Tone.light: 85.0}[tone]!), upload: const Value(Upload.done)));
  }
  for (final k in ['setupSeen', 'setupDone', 'bodyUploaded']) {
    await core.db.write(k, 'yes');
  }
  await core.tick();
  _now = DateTime(real.year, real.month, real.day - (real.weekday == 7 ? 1 : 0), 9);
  await core.tick();
  await core.db.update(core.db.outfits).write(const OutfitsCompanion(renderPath: Value('sample/me.png'), thumbPath: Value('sample/me.png'), renderStatus: Value('done')));
  return core;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final core = await _sample();
  runApp(ProviderScope(overrides: [
    coreProvider.overrideWithValue(core), filesProvider.overrideWithValue(Directory('/')), syncProvider.overrideWithValue(() async => null),
  ], child: const _Desk()));
}

/// A phone-sized frame with switches next to it.
class _Desk extends ConsumerStatefulWidget {
  const _Desk();
  @override
  ConsumerState<_Desk> createState() => _DeskState();
}

class _DeskState extends ConsumerState<_Desk> {
  bool dark = false, large = false, small = false, evening = false, picture = true;

  Future<void> _set(void Function() change) async {
    setState(change);
    final core = ref.read(coreProvider);
    _now = DateTime(_now.year, _now.month, _now.day, evening ? 20 : 9);
    await core.db.update(core.db.outfits).write(OutfitsCompanion(renderPath: Value(picture ? 'sample/me.png' : null), renderStatus: Value(picture ? 'done' : 'waiting')));
    ref.invalidate(homeProvider);
  }

  @override
  Widget build(BuildContext context) {
    final size = small ? const Size(340, 640) : const Size(390, 844), media = MediaQueryData.fromView(View.of(context));
    Widget choice(String label, bool on, void Function(bool) set) => Padding(padding: const EdgeInsets.only(bottom: 8), child: FilterChip(label: Text(label), selected: on, onSelected: (v) => _set(() => set(v))));
    final phone = FittedBox(
        child: Container(
            decoration: BoxDecoration(border: Border.all(color: Colors.black, width: 8), borderRadius: BorderRadius.circular(36)),
            child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: SizedBox.fromSize(
                    size: size,
                    child: MediaQuery(
                        data: media.copyWith(size: size, padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero, platformBrightness: dark ? Brightness.dark : Brightness.light, textScaler: TextScaler.linear(large ? 1.3 : 1)),
                        child: const NextFit())))));
    return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
            backgroundColor: const Color(0xFFCFD4DA),
            body: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Flexible(child: phone),
                  const SizedBox(width: 16),
                  Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    choice('Dark', dark, (v) {
                      dark = v;
                      ref.read(coreProvider).db.write('lookOnce', onceKey(v ? ThemeMode.dark : ThemeMode.light, _now));
                    }), choice('Large text', large, (v) => large = v), choice('Small phone', small, (v) => small = v),
                    choice('After 7 PM', evening, (v) => evening = v), choice('Picture ready', picture, (v) => picture = v),
                  ]),
                ]))));
  }
}
