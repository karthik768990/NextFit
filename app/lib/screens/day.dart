import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../engine/models.dart';
import '../state/state.dart';
import 'common.dart';
import 'item.dart';

/// One day's outfit: the picture on you, or the item photos while there is none, and everything you can do with it.
class DayBody extends ConsumerWidget {
  const DayBody(this.v, {super.key});
  final DayView v;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final core = ref.read(coreProvider), t = Theme.of(context), planned = v.row.status == 'planned', iron = v.ironing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), boxShadow: [BoxShadow(color: t.colorScheme.shadow.withValues(alpha: 0.18), blurRadius: 32, offset: const Offset(0, 14))]),
          child: Change(
              child: Hero(
                  key: ValueKey('${v.row.id} ${v.row.renderPath}'), tag: 'look-${v.row.id}',
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: v.row.renderPath != null
                          ? GestureDetector(
                              onTap: () => Navigator.push(context, PageRouteBuilder(transitionDuration: const Duration(milliseconds: 420), transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child), pageBuilder: (_, _, _) => _FullPicture(v))),
                              child: OnYou(v.row.renderPath))
                          : v.row.renderStatus == 'waiting' ? Sheen(child: FlatLay(v)) : FlatLay(v))))),
      if (v.row.renderPath == null) Padding(padding: const EdgeInsets.only(top: 8), child: _RenderState(v.row)),
      const SizedBox(height: 16),
      if (planned && iron != null) ...[
        Card(
            child: ListTile(
                leading: Change(pop: true, child: Icon(iron.done ? Icons.check_circle : Icons.iron_outlined, key: ValueKey(iron.done), color: iron.done ? t.colorScheme.primary : null)),
                title: Text(iron.done ? 'Ironing is done' : iron.message),
                trailing: iron.done ? null : FilledButton(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          act(context, () => core.ironed(v.row.date));
                        }, child: const Text('Done')))),
        const SizedBox(height: 12),
      ],
      Card(
          child: Column(children: [
        for (final i in [v.look.layer, v.look.top, v.look.bottom, v.look.footwear].nonNulls)
          ListTile(
              leading: _Thumb(v.photos[i.id], i.id),
              title: Text(i.name), subtitle: Text(i.id == v.look.layer?.id ? 'Worn open as a layer' : i.category.name), onTap: () => openItem(context, ref, i.id),
              trailing: planned ? IconButton(tooltip: 'Swap ${i.name}', icon: const Icon(Icons.swap_horiz), onPressed: () => _swap(context, ref, i)) : null),
        if (v.watch case final w?)
          ListTile(
              leading: _Thumb(v.photos[w.id], w.id),
              title: Text(w.name), subtitle: Text('Watch · goes with a ${(v.look.layer ?? v.look.top).tone == Tone.dark ? 'dark' : 'lighter'} top'),
              onTap: () => openItem(context, ref, w.id)),
      ])),
      const SizedBox(height: 12),
      if (v.row.why.isNotEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text.rich(TextSpan(children: [TextSpan(text: 'Why this outfit?  ', style: t.textTheme.labelLarge), TextSpan(text: v.row.why)]))),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (planned)
          FilledButton.tonalIcon(
              icon: const Icon(Icons.refresh), label: const Text('Not this one'),
              onPressed: () => act(context, () => core.flag(v.row.date), done: 'Here is another outfit.')),
        if (planned && v.look.layer == null)
          OutlinedButton.icon(
              icon: const Icon(Icons.layers_outlined), label: const Text('Add a layer'),
              onPressed: () async {
                DateTime? to;
                final ok = await act(context, () async => to = await core.addLayer(v.row.date));
                if (ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('The first outfit moved to ${longDay(to!)}.')));
              }),
        IconButton(
            tooltip: 'I like it', icon: Change(pop: true, child: Icon(v.row.thumbs > 0 ? Icons.thumb_up : Icons.thumb_up_outlined, key: ValueKey(v.row.thumbs > 0), color: v.row.thumbs > 0 ? t.colorScheme.primary : null)),
            onPressed: () {
              HapticFeedback.lightImpact();
              act(context, () => core.thumbs(v.row.date, true));
            }),
        IconButton(
            tooltip: 'I do not like it', icon: Change(pop: true, child: Icon(v.row.thumbs < 0 ? Icons.thumb_down : Icons.thumb_down_outlined, key: ValueKey(v.row.thumbs < 0), color: v.row.thumbs < 0 ? t.colorScheme.primary : null)),
            onPressed: () {
              HapticFeedback.lightImpact();
              act(context, () => core.thumbs(v.row.date, false));
            }),
      ]),
    ]);
  }

  Future<void> _swap(BuildContext context, WidgetRef ref, Item out) async {
    final core = ref.read(coreProvider);
    List<Look> choices = const [];
    if (!await act(context, () async => choices = await core.swapChoices(v.row.date, out.id)) || !context.mounted) return;
    Item into(Look x) => out.id == v.look.layer?.id ? x.layer! : out.id == v.look.top.id ? x.top : out.id == v.look.bottom.id ? x.bottom : x.footwear;
    final to = await showModalBottomSheet<Look>(
        context: context, showDragHandle: true, isScrollControlled: true,
        builder: (c) => DraggableScrollableSheet(
            expand: false, initialChildSize: 0.6,
            builder: (_, s) => ListView(controller: s, children: [
                  ListTile(title: Text('Instead of ${out.name}', style: Theme.of(c).textTheme.titleLarge), subtitle: const Text('Only what fits this day and is still free this week')),
                  if (choices.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Nothing else fits. Try "Not this one" for a whole new outfit.')),
                  for (final x in choices)
                    ListTile(
                        leading: SizedBox(width: 48, height: 48, child: Photo(v.photos[into(x).id])), title: Text(into(x).name),
                        subtitle: Text('${into(x).category.name} · ${toneName(into(x).tone)}'), onTap: () => Navigator.pop(c, x)),
                ])));
    if (to != null && context.mounted) await act(context, () => core.swap(v.row.date, out.id, to));
  }
}

/// The picture of you in an outfit, in the shape the server draws it.
class OnYou extends StatelessWidget {
  const OnYou(this.path, {super.key});
  final String? path;
  @override
  Widget build(BuildContext context) => AspectRatio(aspectRatio: 848 / 1264, child: Photo(path, fit: BoxFit.cover, label: 'You in this outfit'));
}

/// An item's photo at the start of a row; it fades over when the item is swapped.
class _Thumb extends StatelessWidget {
  const _Thumb(this.path, this.id);
  final String? path, id;
  @override
  Widget build(BuildContext context) => SizedBox(width: 48, height: 48, child: Change(child: Photo(path, key: ValueKey(id))));
}

/// The item's own page in the wardrobe, as if it was tapped there.
Future<void> openItem(BuildContext context, WidgetRef ref, String id) async {
  final db = ref.read(coreProvider).db, row = await (db.select(db.items)..where((t) => t.id.equals(id))).getSingleOrNull();
  if (row != null && context.mounted) await Navigator.push(context, MaterialPageRoute(builder: (_) => ItemScreen(row: row)));
}

/// The clothes laid out next to each other, the way you would put them on the bed. They land one after the other.
/// The item photos laid out flat, while there is no picture of you in the outfit.
class FlatLay extends StatelessWidget {
  const FlatLay(this.v, {super.key});
  final DayView v;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme, l = v.look, light = c.brightness == Brightness.light;
    Widget put(int n, Item i, Alignment at, double w, double h, [double turn = 0]) => Align(
        alignment: at, child: FractionallySizedBox(widthFactor: w, heightFactor: h, child: Appear(n * 2, key: ValueKey(i.id), child: Transform.rotate(angle: turn, child: Photo(v.photos[i.id], label: i.name)))));
    return AspectRatio(
        aspectRatio: 4 / 5,
        child: ColoredBox(
            color: Color.lerp(c.surfaceContainerLowest, c.primaryContainer, light ? 0.25 : 0.35)!,
            child: CustomPaint(
                painter: Weave(byName(Genre.values, v.row.genre, Genre.casual), c.primary.withValues(alpha: 0.05), dark: !light),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Stack(children: [
                      put(1, l.bottom, const Alignment(1, -0.6), 0.42, 0.7, 0.03),
                      if (l.layer != null) put(0, l.layer!, const Alignment(-1, -1), 0.58, 0.46, -0.04),
                      put(l.layer == null ? 0 : 2, l.top, l.layer == null ? const Alignment(-1, -0.9) : const Alignment(-0.9, 0.35), l.layer == null ? 0.62 : 0.5, l.layer == null ? 0.56 : 0.4, l.layer == null ? -0.04 : 0),
                      put(3, l.footwear, l.layer == null ? const Alignment(-0.7, 1) : const Alignment(0.6, 1), 0.44, 0.28),
                      if (v.watch case final w?) put(4, w, l.layer == null ? const Alignment(1, 1) : const Alignment(-1, 1), 0.24, 0.18, 0.1),
                    ])))));
  }
}

class _RenderState extends ConsumerWidget {
  const _RenderState(this.o);
  final OutfitRow o;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasBody = ref.watch(settingsProvider).value?['bodyUploaded'] == 'yes';
    final (icon, text) = switch (o.renderStatus) {
      _ when !hasBody => (Icons.person_outline, 'Add your body photo in Settings to see outfits on you.'),
      'waiting' => (Icons.brush_outlined, o.renderNote.isEmpty ? 'Your picture is being drawn.' : 'Your picture is waiting: ${o.renderNote}'),
      'failed' => (Icons.error_outline, 'The picture did not work out: ${o.renderNote}'),
      'done' => (Icons.cloud_download_outlined, 'This picture is on the server.'),
      _ => (Icons.schedule, 'The picture follows when the server can be reached.'),
    };
    return Row(children: [
      Icon(icon, size: 18), const SizedBox(width: 8), Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
      if (o.renderStatus == 'failed')
        TextButton(onPressed: () => act(context, () async => (await ref.read(syncProvider)())?.tryAgain(o)), child: const Text('Try again')),
      if (o.renderStatus == 'done')
        TextButton(onPressed: () => act(context, () async => (await ref.read(syncProvider)())?.again(o), busy: 'Loading the picture'), child: const Text('Load')),
    ]);
  }
}

class _FullPicture extends StatelessWidget {
  const _FullPicture(this.v);
  final DayView v;
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: Colors.black, appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: Colors.white), extendBodyBehindAppBar: true,
      body: InteractiveViewer(maxScale: 6, child: Center(child: Hero(tag: 'look-${v.row.id}', child: Photo(v.row.renderPath, label: 'You in this outfit')))));
}

class DayScreen extends ConsumerWidget {
  const DayScreen(this.date, {super.key});
  final DateTime date;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(dayProvider(dayKey(date)));
    return ClothScaffold(
        appBar: AppBar(title: Text(longDay(date))),
        body: switch (v) {
          AsyncValue(:final error?) => Center(child: Text('$error')),
          AsyncValue(hasValue: true, value: null) => const Center(child: Text('There is no outfit for this day.')),
          AsyncValue(value: final d?) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Align(alignment: Alignment.centerLeft, child: Swatch(byName(Genre.values, d.row.genre, Genre.casual), genreName(byName(Genre.values, d.row.genre, Genre.casual)))), const SizedBox(height: 8), DayBody(d)]),
          _ => const Center(child: CircularProgressIndicator()),
        });
  }
}
