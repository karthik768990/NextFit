import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../engine/models.dart';
import '../state/state.dart';
import 'common.dart';
import 'item.dart';

Future<void> addItems(BuildContext context, ImageSource from) async {
  final p = ImagePicker();
  final x = from == ImageSource.camera
      ? [await p.pickImage(source: from, maxWidth: 4000, maxHeight: 4000, imageQuality: 95)].nonNulls.toList()
      : await p.pickMultiImage(maxWidth: 4000, maxHeight: 4000, imageQuality: 95);
  for (final f in x) {
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ItemScreen(photo: File(f.path))));
  }
}

class WardrobeScreen extends ConsumerWidget {
  const WardrobeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(wardrobeProvider).value, t = Theme.of(context);
    if (w == null) return const Center(child: CircularProgressIndicator());
    final (rows, cats) = w;
    int count(bool Function(Category) ok) => rows.where((r) => r.active && ok(cats[r.categoryId]!)).length;
    final need = [
      for (final (n, want, what) in [
        (count((c) => c.slot == Slot.top && c.genres.contains(Genre.classic)), 3, 'shirts'),
        (count((c) => c.slot == Slot.top && c.genres.contains(Genre.casual)), 3, 'casual tops'),
        (count((c) => c.slot == Slot.bottom), 6, 'pants'),
        (count((c) => c.slot == Slot.bottom && c.genres.contains(Genre.casual)), 3, 'jeans or cargos'),
        (count((c) => c.slot == Slot.footwear), 1, 'shoes'),
      ])
        if (n < want) '$n of $want $what',
    ];
    final groups = {for (final s in [Slot.top, Slot.bottom, Slot.footwear]) s: rows.where((r) => cats[r.categoryId]!.slot == s).toList()};
    const titles = {Slot.top: 'Tops', Slot.bottom: 'Pants', Slot.footwear: 'Footwear'};
    return CustomScrollView(slivers: [
      if (need.isNotEmpty)
        SliverPadding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), sliver: SliverToBoxAdapter(child: Notice('For a full week you still need more clothes. You have ${need.join(', ')}.', icon: Icons.checkroom))),
      for (final MapEntry(key: s, value: items) in groups.entries)
        if (items.isNotEmpty) ...[
          SliverPadding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), sliver: SliverToBoxAdapter(child: Text('${titles[s]} (${items.length})', style: t.textTheme.titleMedium))),
          SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 180, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.72),
                  itemCount: items.length, itemBuilder: (_, n) => Appear(n, child: _Tile(items[n], cats[items[n].categoryId]!)))),
        ],
      const SliverToBoxAdapter(child: SizedBox(height: 190)),
    ]);
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.r, this.c);
  final ItemRow r;
  final Category c;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Press(child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ItemScreen(row: r))),
            child: Opacity(
                opacity: r.active ? 1 : 0.45,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: Padding(padding: const EdgeInsets.all(8), child: Hero(tag: 'item-${r.id}', child: Photo(r.cutoutPath ?? r.photoPath, label: r.name)))),
                  Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.titleSmall),
                        Row(children: [
                          Expanded(child: Text([c.name, if (!r.active) 'paused'].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.bodySmall)),
                          if (r.upload != Upload.done) Icon(Icons.cloud_upload_outlined, size: 16, color: t.colorScheme.outline, semanticLabel: 'Not on the server yet'),
                        ]),
                      ])),
                ])))));
  }
}
