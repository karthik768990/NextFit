import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../services/ports.dart';
import '../services/update.dart';
import '../state/state.dart';

/// Settings → App updates: the installed version, and a newer one when the server has it.
class UpdateCard extends ConsumerStatefulWidget {
  const UpdateCard({super.key});
  @override
  ConsumerState<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends ConsumerState<UpdateCard> {
  String? mine, state;
  AppRelease? newer;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _check(quiet: true);
  }

  Future<void> _check({bool quiet = false}) async {
    final u = await ref.read(updaterProvider)();
    if (u == null) {
      if (mounted) setState(() => state = 'Updates come from your server once it is connected.');
      return;
    }
    setState(() => busy = true);
    final (name, build) = await u.installer.version();
    final problem = await attempt(() async => newer = quiet ? await u.checkIfDue() : await u.check());
    if (!mounted) return;
    ref.invalidate(homeProvider);
    setState(() {
      busy = false;
      mine = 'Version $name (build $build)';
      state = problem != null ? 'Could not check: $problem' : newer == null ? 'Up to date.' : 'NextFit ${newer!.version} is ready.';
    });
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('App updates', style: Theme.of(context).textTheme.titleMedium), const SizedBox(height: 4),
            if (mine != null) Text(mine!),
            Text(state ?? 'Checking…'),
            const SizedBox(height: 8),
            Align(
                alignment: Alignment.centerRight,
                child: newer != null
                    ? FilledButton.icon(icon: const Icon(Icons.system_update), label: const Text('Update'), onPressed: () => startUpdate(context, ref, newer!))
                    : OutlinedButton(onPressed: busy ? null : _check, child: const Text('Check now'))),
          ])));
}

/// Shows what is new, downloads it with a progress bar and hands it to Android, which asks to confirm.
Future<void> startUpdate(BuildContext context, WidgetRef ref, [AppRelease? release]) async {
  final u = await ref.read(updaterProvider)();
  if (u == null || !context.mounted) return;
  final r = release ?? Updater.ready(await u.db.read('updateReady')) ?? await attempt(u.check).then((_) async => Updater.ready(await u.db.read('updateReady')));
  if (!context.mounted) return;
  if (r == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('NextFit is up to date.')));
    return;
  }
  await showModalBottomSheet<void>(context: context, showDragHandle: true, isScrollControlled: true, builder: (_) => _UpdateSheet(u, r));
}

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet(this.updater, this.release);
  final Updater updater;
  final AppRelease release;
  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> with WidgetsBindingObserver {
  double? share;
  String? message;
  bool needsPermission = false, working = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from "Install unknown apps": go on by itself once it is allowed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) async {
    if (s == AppLifecycleState.resumed && needsPermission && await widget.updater.installer.allowed()) _go();
  }

  Future<void> _go() async {
    setState(() {
      working = true;
      needsPermission = false;
      message = null;
    });
    try {
      await widget.updater.install(widget.release, (x) {
        if (mounted) setState(() => share = x);
      });
      if (mounted) setState(() => message = 'Installing. NextFit closes for a moment and Android says when it is updated; your clothes and plans stay. The first time, Android asks you to confirm.');
    } on NeedsPermission {
      if (mounted) setState(() => needsPermission = true);
    } on Exception catch (e) {
      if (mounted) setState(() => message = e is Offline ? 'The server cannot be reached. Is Tailscale on?' : '$e'.replaceFirst('FormatException: ', ''));
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.release, t = Theme.of(context).textTheme;
    return SafeArea(
        child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('NextFit ${r.version}', style: t.titleLarge),
              const SizedBox(height: 8),
              Text(r.notes.isEmpty ? 'A new version from your server.' : r.notes),
              const SizedBox(height: 4),
              Text('${(r.size / (1 << 20)).toStringAsFixed(1)} MB over Tailscale.', style: t.bodySmall),
              const SizedBox(height: 16),
              if (working) ...[LinearProgressIndicator(value: share), const SizedBox(height: 8), Text(share == null || share! < 1 ? 'Downloading…' : 'Installing…')],
              if (needsPermission) ...[
                const Text('Android needs your permission once: turn on "Allow from this source" for NextFit, then come back here.'),
                const SizedBox(height: 8),
              ],
              if (message != null) ...[Text(message!), const SizedBox(height: 8)],
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Later')),
                const SizedBox(width: 8),
                needsPermission
                    ? FilledButton(onPressed: widget.updater.installer.askToAllow, child: const Text('Open settings'))
                    : FilledButton.icon(icon: const Icon(Icons.system_update), label: const Text('Update'), onPressed: working ? null : _go),
              ]),
            ])));
  }
}
