import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/http_server.dart';
import '../services/platform.dart';
import '../state/state.dart';
import 'common.dart';

/// Pieces that Setup and Settings share.
class ServerCard extends ConsumerStatefulWidget {
  const ServerCard({super.key, this.onSaved});
  final VoidCallback? onSaved;
  @override
  ConsumerState<ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends ConsumerState<ServerCard> {
  final address = TextEditingController(), token = TextEditingController();
  Map<String, dynamic>? health;

  @override
  void initState() {
    super.initState();
    attempt(() async {
      final s = await readServer();
      if (s != null && mounted) {
        setState(() {
          address.text = s.$1;
          token.text = s.$2;
        });
      }
    });
  }

  @override
  void dispose() {
    address.dispose();
    token.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    final core = ref.read(coreProvider);
    final ok = await act(context, () async {
      final h = await HttpServerApi(address.text, token.text.trim()).health();
      await saveServer(address.text, token.text);
      await core.db.write('serverSet', 'yes');
      if (mounted) setState(() => health = h);
      await core.phone.syncSoon();
    }, done: 'Connected and saved.', busy: 'Connecting');
    if (ok) widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Server', style: Theme.of(context).textTheme.titleMedium), const SizedBox(height: 4),
            const Text('Your Tailscale address and the token from the server setup.'), const SizedBox(height: 12),
            TextField(controller: address, keyboardType: TextInputType.url, autocorrect: false, decoration: const InputDecoration(labelText: 'Address', hintText: 'server.tail1234.ts.net')),
            const SizedBox(height: 12),
            TextField(controller: token, obscureText: true, autocorrect: false, enableSuggestions: false, decoration: const InputDecoration(labelText: 'Token')),
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerRight, child: FilledButton.tonal(onPressed: _test, child: const Text('Test and save'))),
            if (health case final h?) ...[
              Text('GPU: ${h['gpu'] == null ? 'not readable' : '${h['gpu']['free_gb']} of ${h['gpu']['total_gb']} GB free'} · disk: ${h['disk_free_gb']} GB free'),
              if (h['can_pause_others'] != true) const Text('Pausing other GPU jobs is not set up, so pictures wait until the GPU is free.'),
              for (final w in h['warnings'] as List) Padding(padding: const EdgeInsets.only(top: 8), child: Notice('$w', icon: Icons.warning_amber, error: true)),
            ],
          ])));
}

class BodyCard extends ConsumerWidget {
  const BodyCard({super.key});

  Future<void> _pick(BuildContext context, WidgetRef ref, ImageSource from) async {
    final x = await ImagePicker().pickImage(source: from, maxWidth: 4000, maxHeight: 4000, imageQuality: 95);
    if (x == null || !context.mounted) return;
    await act(context, () async {
      final sync = await ref.read(syncProvider)();
      if (sync == null) throw const FormatException('Connect the server first.');
      try {
        await sync.uploadBody(File(x.path));
      } finally {
        await File(x.path).delete(); // the photo is kept only on the server, encrypted
      }
    }, done: 'Your photo is ready.', busy: 'Checking your photo. This can take a minute.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final has = ref.watch(settingsProvider).value?['bodyUploaded'] == 'yes';
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Expanded(child: Text('Your body photo', style: Theme.of(context).textTheme.titleMedium)), if (has) const Icon(Icons.check_circle)]), const SizedBox(height: 4),
              const Text('From the front, head to feet, plain background, fitted clothes. It goes only to your own server and is stored there encrypted.'), const SizedBox(height: 12),
              Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
                OutlinedButton.icon(onPressed: () => _pick(context, ref, ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Camera')),
                FilledButton.tonalIcon(onPressed: () => _pick(context, ref, ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: Text(has ? 'Replace' : 'Choose photo')),
              ]),
            ])));
  }
}

/// What Android has to allow so that planning, pictures and reminders go on while the app is closed.
const backgroundNeeds = [
  (Permission.notification, 'Notifications'), (Permission.scheduleExactAlarm, 'Exact alarms'), (Permission.ignoreBatteryOptimizations, 'Run while the phone sleeps'),
];

Future<List<Permission>> missingPermissions() async {
  if (kIsWeb) return const []; // the browser preview
  try {
    return [for (final (p, _) in backgroundNeeds) if (!await _allowed(p)) p];
  } on MissingPluginException {
    return const [];
  }
}

Future<bool> _allowed(Permission p) => p == Permission.scheduleExactAlarm ? AndroidPhone.exactAlarms() : p.isGranted;

/// Returns true when Android does not show the question any more.
Future<bool> _request(Permission p) async {
  if (p == Permission.scheduleExactAlarm) {
    await AndroidPhone.askExactAlarms();
    return false;
  }
  return (await p.request()).isPermanentlyDenied;
}

final missingProvider = FutureProvider<List<Permission>>((_) => missingPermissions());

/// Asks for everything that is still missing, one Android question after the other.
Future<void> allowBackground(WidgetRef ref) async {
  final core = ref.read(coreProvider);
  var blocked = false;
  for (final p in await missingPermissions()) {
    blocked |= await _request(p);
  }
  if (blocked) await openAppSettings(); // Android does not show the question any more
  await core.refresh(); // reminders are set again, now to the minute
  if (ref.context.mounted) ref.invalidate(missingProvider);
}

/// Shown by itself the first time. After that Home keeps a notice for as long as something is missing.
Future<void> offerBackground(BuildContext context, WidgetRef ref) async {
  final db = ref.read(coreProvider).db;
  if (await db.read('backgroundAsked') == 'yes' || (await missingPermissions()).isEmpty || !context.mounted) return;
  await db.write('backgroundAsked', 'yes');
  if (!context.mounted) return;
  final yes = await showModalBottomSheet<bool>(
      context: context, showDragHandle: true, isScrollControlled: true,
      builder: (c) => SafeArea(
          child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Let NextFit work in the background', style: Theme.of(c).textTheme.titleLarge), const SizedBox(height: 12),
                const Text('Then your week is planned, your pictures arrive and ironing reminders come on time, also when the app is closed. Android asks you about each permission.'), const SizedBox(height: 20),
                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Allow')),
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
              ]))));
  if (yes == true && context.mounted) await act(context, () => allowBackground(ref));
}

class AlarmCard extends StatefulWidget {
  const AlarmCard({super.key});
  @override
  State<AlarmCard> createState() => _AlarmCardState();
}

class _AlarmCardState extends State<AlarmCard> with WidgetsBindingObserver {
  Map<Permission, bool> on = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _read();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _read();
  }

  Future<void> _read() => attempt(() async {
        final now = {for (final (p, _) in backgroundNeeds) p: await _allowed(p)};
        if (mounted) setState(() => on = now);
      });

  Future<void> _ask(Permission p) async {
    if (await _request(p)) await openAppSettings();
    await _read();
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Reminders and background work', style: Theme.of(context).textTheme.titleMedium),
            for (final (p, name) in backgroundNeeds)
              ListTile(contentPadding: EdgeInsets.zero, title: Text(name), trailing: on[p] == true ? const Icon(Icons.check_circle) : OutlinedButton(onPressed: () => _ask(p), child: const Text('Allow'))),
            const Text('Some phones (Xiaomi, Redmi, Realme, Oppo, Vivo, OnePlus) also stop apps by themselves: turn on Autostart for NextFit in the phone\'s settings.'), const SizedBox(height: 8),
            const Text('To test: press the button, lock the phone and wait one minute.'),
            Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                    onPressed: () => act(context, () async => AndroidPhone.test(DateTime.now().add(const Duration(minutes: 1)), await ProviderScope.containerOf(context).read(brandProvider.future)), done: 'A test reminder comes in one minute.'),
                    child: const Text('Test alarms'))),
          ])));
}

/// Brings wardrobe, taste, settings and history back from the server.
Future<bool> restoreFromServer(BuildContext context, WidgetRef ref) async {
  if (!await confirm(context, 'Restore from the server?', 'Items and settings on this phone are replaced by the ones on the server.', 'Restore') || !context.mounted) return false;
  return act(context, () async {
    final sync = await ref.read(syncProvider)();
    if (sync == null) throw const FormatException('Connect the server first.');
    await sync.restore();
  }, done: 'Everything is back.', busy: 'Loading your wardrobe');
}
