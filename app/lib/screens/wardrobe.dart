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

/// The product name in what a shop app shares: "Check out Peter England Men Slim Fit Shirt on Flipkart https://…".
/// Nothing is downloaded: shops do not allow it, so the picture comes from a screenshot.
String? productName(String shared) {
  const shops = r'(?:amazon|flipkart|myntra|ajio|meesho|nykaa|tata ?cliq|snapdeal|h&m|zara|uniqlo)(?:\.\w+)*';
  var t = shared.replaceAll(RegExp(r'https?://\S+|www\.\S+'), ' ').replaceAll(RegExp(r'\b(?:hey|hi|hello|wow)\b[!,.]*', caseSensitive: false), ' ');
  t = t.replaceAll(RegExp(r'(?:for |at |@ )?(?:₹|rs\.? ?|inr ?)\s?[\d,.]+', caseSensitive: false), ' ');
  t = t.replaceAll(RegExp(r'(?:check out|look at|have a look at|i found|found)\s+(?:this|these)?\s*(?:product|item|deal|on)?\s*(?:on\s+' '$shops' r')?\s*[:\-–]?', caseSensitive: false), ' ');
  t = t.replaceAll(RegExp(r'\s(?:on|at|from|via)\s+' '$shops' r'\b', caseSensitive: false), ' ');
  t = t.replaceAll(RegExp('^\\s*$shops\\s*[:\\-–|]', caseSensitive: false), ' ');
  t = t.split('\n').map((l) => l.trim()).firstWhere((l) => RegExp(r'[A-Za-z]{3}').hasMatch(l), orElse: () => '');
  t = t.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'^[\s:\-–|,.!]+|[\s:\-–|,.!]+$'), '');
  if (!RegExp(r'[A-Za-z]{3}').hasMatch(t) || RegExp('^(?:$shops|this product|product)\$', caseSensitive: false).hasMatch(t)) return null;
  if (t.length <= 60) return t;
  final cut = t.substring(0, 60), space = cut.lastIndexOf(' ');
  return (space > 30 ? cut.substring(0, space) : cut).replaceAll(RegExp(r'[\s(,\-–]+$'), '');
}

/// A link from a shop app: ask for a screenshot of the product picture.
Future<void> addFromShop(BuildContext context, String shared) async {
  final name = productName(shared);
  final go = await showModalBottomSheet<bool>(
      context: context, showDragHandle: true, isScrollControlled: true,
      builder: (c) => SafeArea(
          child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Add from a shop', style: Theme.of(c).textTheme.titleLarge),
                if (name != null) ...[const SizedBox(height: 8), Text(name, style: Theme.of(c).textTheme.titleMedium)],
                const SizedBox(height: 12),
                const Text('Shop apps share a link, not the picture, and NextFit does not download from shops. So take the picture yourself:'),
                const SizedBox(height: 8),
                const Text('1. In the shop app, open the product photo full screen.\n2. Take a screenshot.\n3. Press Share on the screenshot and choose NextFit, or choose it below.'),
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
                  const SizedBox(width: 8),
                  FilledButton.icon(icon: const Icon(Icons.photo_library_outlined), label: const Text('Choose the screenshot'), onPressed: () => Navigator.pop(c, true)),
                ]),
              ]))));
  if (go != true || !context.mounted) return;
  final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 4000, maxHeight: 4000, imageQuality: 95);
  if (x != null && context.mounted) await Navigator.push(context, MaterialPageRoute(builder: (_) => ItemScreen(photo: File(x.path), name: name)));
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
    final groups = {for (final s in _titles.keys) s: rows.where((r) => cats[r.categoryId]!.slot == s).toList()};
    Widget grid(List<ItemRow> items, double size) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: size, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.72),
            itemCount: items.length, itemBuilder: (_, n) => Appear(n, child: _Tile(items[n], cats[items[n].categoryId]!))));
    const end = SliverToBoxAdapter(child: SizedBox(height: 190));
    final all = CustomScrollView(key: const PageStorageKey('All'), slivers: [
      if (need.isNotEmpty)
        SliverPadding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), sliver: SliverToBoxAdapter(child: Notice('For a full week you still need more clothes. You have ${need.join(', ')}.', icon: Icons.checkroom))),
      for (final MapEntry(key: s, value: items) in groups.entries)
        if (items.isNotEmpty) ...[
          SliverPadding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), sliver: SliverToBoxAdapter(child: Text('${_titles[s]} (${items.length})', style: t.textTheme.titleMedium))),
          grid(items, 180),
        ],
      end,
    ]);
    Widget only(Slot s) => groups[s]!.isEmpty
        ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text('No ${_titles[s]!.toLowerCase()} yet. Add them with the + button.', textAlign: TextAlign.center)))
        : CustomScrollView(key: PageStorageKey(s), slivers: [const SliverToBoxAdapter(child: SizedBox(height: 12)), grid(groups[s]!, 240), end]);
    Widget label(String name, int n) => Tab(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(name), const SizedBox(width: 6),
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(color: t.colorScheme.secondaryContainer, borderRadius: BorderRadius.circular(10)),
              child: Text('$n', style: t.textTheme.labelSmall?.copyWith(color: t.colorScheme.onSecondaryContainer))),
        ]));
    return DefaultTabController(
        length: 1 + _titles.length,
        child: Column(children: [
          TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            label('All', rows.length),
            for (final MapEntry(key: s, value: name) in _titles.entries) label(name, groups[s]!.length),
          ]),
          Expanded(child: TabBarView(children: [all, for (final s in _titles.keys) only(s)])),
        ]));
  }
}

const _titles = {Slot.top: 'Tops', Slot.bottom: 'Pants', Slot.footwear: 'Footwear', Slot.watch: 'Watches'};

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
