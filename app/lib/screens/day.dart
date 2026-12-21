import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../engine/models.dart';
import '../state/state.dart';
import 'common.dart';

/// One day's outfit: the picture on you, or the item photos while there is none, and everything you can do with it.
class DayBody extends ConsumerWidget {
  const DayBody(this.v, {super.key});
  final DayView v;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final core = ref.read(coreProvider), t = Theme.of(context), planned = v.row.status == 'planned', iron = v.ironing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: ColoredBox(
              color: t.colorScheme.surfaceContainerHigh,
              child: v.row.renderPath != null
                  ? GestureDetector(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _FullPicture(v.row.renderPath!))),
                      child: AspectRatio(aspectRatio: 2 / 3, child: Photo(v.row.renderPath, label: 'You in this outfit')))
                  : _ItemPhotos(v))),
      if (v.row.renderPath == null) Padding(padding: const EdgeInsets.only(top: 8), child: _RenderState(v.row)),
      const SizedBox(height: 16),
      if (planned && iron != null) ...[
        Card(
            child: ListTile(
                leading: Icon(iron.done ? Icons.check_circle : Icons.iron_outlined, color: iron.done ? t.colorScheme.primary : null),
                title: Text(iron.done ? 'Ironing is done' : iron.message),
                trailing: iron.done ? null : FilledButton(onPressed: () => act(context, () => core.ironed(v.row.date)), child: const Text('Done')))),
        const SizedBox(height: 12),
      ],
      Card(
          child: Column(children: [
        for (final i in [v.look.layer, v.look.top, v.look.bottom, v.look.footwear].nonNulls)
          ListTile(
              leading: SizedBox(width: 44, height: 44, child: Photo(v.photos[i.id])),
              title: Text(i.name), subtitle: Text(i.id == v.look.layer?.id ? 'Worn open as a layer' : i.category.name),
              trailing: planned ? IconButton(tooltip: 'Swap ${i.name}', icon: const Icon(Icons.swap_horiz), onPressed: () => _swap(context, ref, i)) : null),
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
            tooltip: 'I like it', isSelected: v.row.thumbs > 0, icon: const Icon(Icons.thumb_up_outlined), selectedIcon: const Icon(Icons.thumb_up),
            onPressed: () => act(context, () => core.thumbs(v.row.date, true))),
        IconButton(
            tooltip: 'I do not like it', isSelected: v.row.thumbs < 0, icon: const Icon(Icons.thumb_down_outlined), selectedIcon: const Icon(Icons.thumb_down),
            onPressed: () => act(context, () => core.thumbs(v.row.date, false))),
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

class _ItemPhotos extends StatelessWidget {
  const _ItemPhotos(this.v);
  final DayView v;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(12),
      child: Column(children: [
        for (final i in [v.look.layer, v.look.top, v.look.bottom, v.look.footwear].nonNulls)
          SizedBox(height: i.slot == Slot.footwear ? 110 : 160, child: Padding(padding: const EdgeInsets.all(6), child: Photo(v.photos[i.id], label: i.name))),
      ]));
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
  const _FullPicture(this.path);
  final String path;
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: Colors.black, appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: Colors.white), extendBodyBehindAppBar: true,
      body: InteractiveViewer(maxScale: 6, child: Center(child: Photo(path, label: 'You in this outfit'))));
}

class DayScreen extends ConsumerWidget {
  const DayScreen(this.date, {super.key});
  final DateTime date;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(dayProvider(dayKey(date)));
    return Scaffold(
        appBar: AppBar(title: Text(longDay(date))),
        body: switch (v) {
          AsyncValue(:final error?) => Center(child: Text('$error')),
          AsyncValue(hasValue: true, value: null) => const Center(child: Text('There is no outfit for this day.')),
          AsyncValue(value: final d?) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Text(genreName(byName(Genre.values, d.row.genre, Genre.casual)), style: Theme.of(context).textTheme.titleMedium), const SizedBox(height: 8), DayBody(d)]),
          _ => const Center(child: CircularProgressIndicator()),
        });
  }
}
