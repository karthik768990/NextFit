import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../state/state.dart';
import 'style.dart';

export 'style.dart';

const dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String longDay(DateTime d) => '${dayNames[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
String genreName(Genre g) => g == Genre.classic ? 'Classic' : 'Casual';
String toneName(Tone t) => const {Tone.light: 'Light', Tone.medium: 'Medium', Tone.dark: 'Dark'}[t]!;

const listPadding = EdgeInsets.fromLTRB(16, 8, 16, 32);

/// The bar at the bottom floats over the lists of the four main screens.
const tabPadding = EdgeInsets.fromLTRB(16, 8, 16, 128);

/// A screen on cloth, with the colour of the day.
class ClothScaffold extends ConsumerWidget {
  const ClothScaffold({super.key, this.appBar, required this.body, this.moving = false});
  final PreferredSizeWidget? appBar;
  final Widget body;
  final bool moving;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Cloth(
      mood: ref.watch(moodProvider).value, moving: moving, child: Scaffold(appBar: appBar, body: SoftTop(child: Entrance(child: body))));
}

/// Sun or moon in the top bar: one press switches between light and dark. It holds until the week is over.
class ThemeButton extends ConsumerWidget {
  const ThemeButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(lookProvider).value ?? ThemeMode.light;
    final dark = saved == ThemeMode.system ? MediaQuery.platformBrightnessOf(context) == Brightness.dark : saved == ThemeMode.dark;
    return IconButton(
        tooltip: dark ? 'Switch to light' : 'Switch to dark', iconSize: 22,
        icon: Change(pop: true, child: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, key: ValueKey(dark))),
        onPressed: () {
          HapticFeedback.selectionClick();
          final core = ref.read(coreProvider), to = dark ? ThemeMode.light : ThemeMode.dark;
          act(context, () => core.db.write('lookOnce', onceKey(to, core.now())));
        });
  }
}

/// A picture from the phone's storage, with a calm stand-in when it is missing.
class Photo extends StatelessWidget {
  const Photo(this.path, {super.key, this.fit = BoxFit.contain, this.label, this.at = Alignment.center});
  final Alignment at;
  final String? path, label;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    final none = Center(child: Icon(Icons.checkroom, size: 32, color: Theme.of(context).colorScheme.outline));
    if (kIsWeb && path != null) return Image.network(path!, fit: fit, alignment: at, semanticLabel: label, errorBuilder: (_, _, _) => none); // only the browser preview
    return path == null ? none : Image.file(File(path!), fit: fit, alignment: at, semanticLabel: label, gaplessPlayback: true, errorBuilder: (_, _, _) => none);
  }
}

/// A card that gives a little under the finger and opens something when tapped.
class TapCard extends StatelessWidget {
  const TapCard({super.key, required this.onTap, required this.child, this.shape});
  final VoidCallback? onTap;
  final ShapeBorder? shape;
  final Widget child;
  @override
  Widget build(BuildContext context) => Press(child: Card(clipBehavior: Clip.antiAlias, shape: shape, child: InkWell(onTap: onTap, child: child)));
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.icon = Icons.info_outline, this.actions = const [], this.error = false});
  final String text;
  final IconData icon;
  final List<Widget> actions;
  final bool error;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Card(
        color: error ? c.errorContainer : c.secondaryContainer,
        child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 20), const SizedBox(width: 12), Expanded(child: Text(text))]),
              if (actions.isNotEmpty) Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, children: actions)),
            ])));
  }
}

/// Runs a step, shows that it is working, and says what went wrong. Returns true when it worked.
Future<bool> act(BuildContext context, Future<void> Function() step, {String? done, String? busy}) async {
  final bar = ScaffoldMessenger.of(context), nav = Navigator.of(context, rootNavigator: true);
  if (busy != null) {
    showDialog(
        context: context, barrierDismissible: false, useRootNavigator: true,
        builder: (_) => PopScope(canPop: false, child: AlertDialog(content: Row(children: [const CircularProgressIndicator(), const SizedBox(width: 20), Expanded(child: Text(busy))]))));
  }
  final problem = await attempt(step);
  if (busy != null) nav.pop();
  bar.clearSnackBars();
  if (problem != null || done != null) bar.showSnackBar(SnackBar(content: Text(problem ?? done!), duration: Duration(seconds: problem == null ? 3 : 8)));
  return problem == null;
}

/// A question in a sheet from the bottom: the title, then [body] with its own buttons. True when one of them pops true.
Future<bool> askSheet(BuildContext context, String title, List<Widget> Function(BuildContext c) body,
        {double bottom = 16, CrossAxisAlignment cross = CrossAxisAlignment.start}) async =>
    await showModalBottomSheet<bool>(
        context: context, showDragHandle: true, isScrollControlled: true,
        builder: (c) => SafeArea(
            child: Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, bottom),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: cross, children: [
                  Text(title, style: Theme.of(c).textTheme.titleLarge),
                  ...body(c),
                ])))) ==
    true;

Future<bool> confirm(BuildContext context, String title, String text, String yes) async =>
    await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(title: Text(title), content: Text(text), actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
            ])) ??
    false;
