import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' show NotificationResponse;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nextfit_brand/nextfit_brand.dart';

import 'brand/brand.dart';
import 'engine/models.dart';
import 'engine/rules.dart';
import 'screens/cards.dart';
import 'screens/common.dart';
import 'screens/history.dart';
import 'screens/home.dart';
import 'screens/item.dart';
import 'screens/settings.dart';
import 'screens/setup.dart';
import 'screens/wardrobe.dart';
import 'screens/update.dart';
import 'screens/week.dart';
import 'services/platform.dart';
import 'services/ports.dart';
import 'state/state.dart';

/// Pressing a notification opens Home; the update notification opens the update.
final goHome = StreamController<void>.broadcast(), goUpdate = StreamController<void>.broadcast();
var _openUpdate = false; // the app was started by the update notification

void _tap(NotificationResponse r) => r.payload == 'update' ? goUpdate.add(null) : goHome.add(null);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final problem = await attempt(() async {
    await AndroidPhone.init(onTap: _tap);
    final launch = await AndroidPhone.notifications.getNotificationAppLaunchDetails();
    _openUpdate = launch?.didNotificationLaunchApp == true && launch?.notificationResponse?.payload == 'update';
  });
  if (problem != null) debugPrint('notifications: $problem'); // the app itself still works
  final app = await App.open();
  await app.core.firstStart();
  final db = app.core.db, look = lookOf({for (final r in await db.select(db.kv).get()) r.key: r.value}, app.core.now());
  final logo = variantFor(day(app.core.now()), await app.core.anchor());
  await attempt(() => loadLogo(logo));
  NextfitBrand.onHome(() => goHome.add(null));
  runApp(ProviderScope(overrides: [
    coreProvider.overrideWithValue(app.core), filesProvider.overrideWithValue(app.files), syncProvider.overrideWithValue(app.sync), updaterProvider.overrideWithValue(app.updater),
  ], child: NextFit(firstLook: look, firstLogo: logo)));
  unawaited(attempt(AndroidPhone.startBackground));
}

class NextFit extends ConsumerWidget {
  const NextFit({super.key, this.firstLook = ThemeMode.light, this.firstLogo});

  /// Known before the first frame, so that the app does not flash in the wrong one.
  final ThemeMode firstLook;
  final BrandVariant? firstLogo;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kv = ref.watch(settingsProvider).value, mood = ref.watch(moodProvider).value;
    return MaterialApp(
        title: 'NextFit', debugShowCheckedModeBanner: false, theme: theme(Brightness.light, mood), darkTheme: theme(Brightness.dark, mood),
        themeMode: ref.watch(lookProvider).value ?? firstLook,
        themeAnimationDuration: const Duration(milliseconds: 900), themeAnimationCurve: Curves.easeInOut, // teal melts into denim and back
        builder: (_, child) => BrandIntro(first: firstLogo, child: child!),
        home: kv == null ? const Cloth(child: SizedBox()) : kv['setupSeen'] == 'yes' ? const Shell() : const SetupScreen());
  }
}

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});
  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> with WidgetsBindingObserver {
  static const _share = MethodChannel('nextfit/share');
  int tab = 0;
  Timer? minute;
  StreamSubscription<void>? taps, updateTaps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    minute = Timer.periodic(const Duration(minutes: 1), (_) {
      ref.invalidate(homeProvider); // Home switches at 7 PM while it is open
      _sync(); // a finished picture shows up by itself
    });
    taps = goHome.stream.listen((_) {
      if (!mounted) return;
      Navigator.popUntil(context, (r) => r.isFirst);
      setState(() => tab = 0);
    });
    updateTaps = goUpdate.stream.listen((_) {
      if (mounted) startUpdate(context, ref);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      unawaited(_catchUp());
      if (_openUpdate) {
        _openUpdate = false;
        unawaited(startUpdate(context, ref));
        return;
      }
      await attempt(() => offerBackground(context, ref));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    minute?.cancel();
    taps?.cancel();
    updateTaps?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _catchUp();
    if (state == AppLifecycleState.paused) attempt(_backUpLater);
  }

  /// Something changed just before the app was closed: Android finishes the backup in the background.
  Future<void> _backUpLater() async {
    final core = ref.read(coreProvider), sync = await ref.read(syncProvider)();
    if (sync != null && await sync.backupDue()) await core.phone.syncSoon();
  }

  Future<void> _catchUp() async {
    if (!mounted) return;
    ref.invalidate(homeProvider);
    ref.invalidate(brandProvider); // the day or the time zone may be a different one by now
    ref.invalidate(missingProvider);
    await _shared();
    await attempt(ref.read(coreProvider).tick);
    await _sync();
    await attempt(() async {
      await (await ref.read(updaterProvider)())?.checkIfDue();
      if (mounted) ref.invalidate(homeProvider); // shows or hides "NextFit … is ready"
    });
  }

  Future<void> _sync() async {
    if (!mounted) return;
    final core = ref.read(coreProvider), sync = ref.read(syncProvider);
    try {
      await (await sync())?.run();
    } on Offline {
      // Quiet: the app works without the server and tries again by itself.
    } on ServerError catch (e) {
      await core.db.write('serverProblem', e.message);
    } on Exception catch (e) {
      debugPrint('sync: $e');
    }
  }

  /// A photo or screenshot that was shared from another app becomes a new item. A shop link asks for a screenshot.
  Future<void> _shared() async {
    final Map<String, String>? got;
    try {
      got = await _share.invokeMapMethod<String, String>('take');
    } on MissingPluginException {
      return;
    } on PlatformException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'The shared picture could not be read.')));
      return;
    }
    if (got == null || !mounted) return;
    if (got['path'] case final path?) {
      unawaited(Navigator.push(context, MaterialPageRoute(builder: (_) => ItemScreen(photo: File(path)))));
    } else if (got['text'] case final text?) {
      await addFromShop(context, text);
    }
  }

  @override
  Widget build(BuildContext context) => Cloth(
      mood: ref.watch(moodProvider).value,
      child: Scaffold(
          extendBody: true,
          appBar: AppBar(title: Change(child: tab == 0 ? const BrandTitle() : Text(const ['', 'This week', 'Wardrobe', 'History'][tab], key: ValueKey(tab))), actions: [
            const ThemeButton(),
            IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
          ]),
          body: SoftTop(child: Change(child: Entrance(key: ValueKey(tab), child: const [HomeScreen(), WeekScreen(), WardrobeScreen(), HistoryScreen()][tab]))),
          floatingActionButton: tab != 2 ? null : FloatingActionButton.extended(icon: const Icon(Icons.add), label: const Text('Add clothes'), onPressed: _add),
          bottomNavigationBar: _bar(Theme.of(context).colorScheme)));

  Widget _bar(ColorScheme c) => SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), boxShadow: [BoxShadow(color: c.shadow.withValues(alpha: 0.16), blurRadius: 24, offset: const Offset(0, 8))]),
          child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: MediaQuery.removePadding(
                  context: context, removeTop: true, removeBottom: true,
                  child: NavigationBar(
                      height: 68, backgroundColor: c.surfaceContainerLowest, selectedIndex: tab, animationDuration: const Duration(milliseconds: 450),
                      onDestinationSelected: (i) {
                        HapticFeedback.selectionClick();
                        setState(() => tab = i);
                      },
                      destinations: const [
                        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
                        NavigationDestination(icon: Icon(Icons.calendar_view_week_outlined), selectedIcon: Icon(Icons.calendar_view_week), label: 'Week'),
                        NavigationDestination(icon: Icon(Icons.checkroom_outlined), selectedIcon: Icon(Icons.checkroom), label: 'Wardrobe'),
                        NavigationDestination(icon: Icon(Icons.history), label: 'History'),
                      ])))));

  Future<void> _add() async {
    final from = await showModalBottomSheet<ImageSource>(
        context: context, showDragHandle: true,
        builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), subtitle: const Text('Lay it flat on a plain background'), onTap: () => Navigator.pop(c, ImageSource.camera)),
              ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose photos'), subtitle: const Text('Also screenshots of a product page'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
              const ListTile(leading: Icon(Icons.share_outlined), title: Text('From another app'), subtitle: Text('Press Share there and choose NextFit')),
            ])));
    if (from != null && mounted) await addItems(context, from);
  }
}
