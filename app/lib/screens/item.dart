import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../data/db.dart';
import '../engine/models.dart';
import '../state/state.dart';
import 'common.dart';

/// Adds a photographed item or edits one. The server suggests, the user decides.
class ItemScreen extends ConsumerStatefulWidget {
  const ItemScreen({super.key, this.row, this.photo, this.name}) : assert((row == null) != (photo == null));
  final ItemRow? row;
  final File? photo;

  /// The product name from a shop link, as a start.
  final String? name;
  @override
  ConsumerState<ItemScreen> createState() => _ItemScreenState();
}

class _ItemScreenState extends ConsumerState<ItemScreen> {
  late final ItemRow? row = widget.row;
  late final String id = row?.id ?? List.generate(16, (_) => Random.secure().nextInt(16).toRadixString(16)).join();
  late final name = TextEditingController(text: row?.name ?? widget.name), description = TextEditingController(text: row?.description);
  late String? categoryId = row?.categoryId, cutout = row?.cutoutPath, typeGuess = row?.typeGuess;
  late Tone tone = byName(Tone.values, row?.tone, Tone.medium);
  late String fit = row?.fit ?? 'regular';
  late bool toneSet = row?.toneOverridden ?? false, canLayer = row?.canLayer ?? false, iron = row?.needsIroning ?? false, active = row?.active ?? true;
  late List<double> lab = row == null ? [50, 0, 0] : [row!.labL, row!.labA, row!.labB];
  late Upload upload = row?.upload ?? Upload.photo;
  late String photoPath = row?.photoPath ?? widget.photo!.path;
  bool looking = false, wasGuessed = false;
  String? note, autoName;

  @override
  void initState() {
    super.initState();
    if (row == null) _look();
  }

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    super.dispose();
  }

  /// Keeps the photo in the app's own folder and asks the server what it sees.
  Future<void> _look([String? slot]) async {
    setState(() => looking = true);
    final problem = await attempt(() async {
      final own = File(p.join(ref.read(filesProvider).path, 'photos', '$id${p.extension(photoPath).toLowerCase()}'))..parent.createSync(recursive: true);
      if (photoPath != own.path) {
        final picked = File(photoPath);
        await picked.copy(own.path);
        photoPath = own.path;
        await picked.delete(); // the picker and the share screen only hand over temporary copies
      }
      final sync = await ref.read(syncProvider)();
      if (sync == null) throw const FormatException('Without a server, please fill this in yourself.');
      final (answer, file) = await sync.look(id, own, slot);
      if (!mounted) return;
      final d = answer['detected'] as Map<String, dynamic>, cats = await ref.read(coreProvider).categories();
      await FileImage(File(file)).evict(); // same name, new picture
      cutout = file;
      typeGuess = d['type'];
      lab = [for (final x in d['colour_lab'] as List) (x as num).toDouble()];
      upload = Upload.details;
      if (!toneSet) tone = byName(Tone.values, d['tone'], Tone.medium);
      if (description.text.isEmpty) description.text = answer['description'];
      if (categoryId == null) {
        categoryId = d['type'];
        wasGuessed = true;
        iron = cats[categoryId]?.needsIroning ?? false;
      }
      final colour = '${d['colour_name']}';
      if (name.text.isEmpty || name.text == autoName) name.text = autoName = '${colour[0].toUpperCase()}${colour.substring(1)} ${cats[categoryId]!.name.toLowerCase()}';
    });
    if (mounted) {
      setState(() {
        looking = false;
        note = problem;
      });
    }
  }

  void _setCategory(Category c, Map<String, Category> cats) {
    final before = cats[categoryId]?.slot, again = upload != Upload.photo && before != null && before != c.slot;
    setState(() {
        // Name and description follow the correction as long as they still carry the old kind.
        final old = cats[categoryId];
        if (old != null) {
          final auto = name.text == autoName;
          name.text = name.text.replaceFirst(old.name.toLowerCase(), c.name.toLowerCase());
          if (auto) autoName = name.text;
          description.text = description.text.replaceFirst(_words[old.id] ?? '\u0000', _words[c.id] ?? c.name.toLowerCase());
        }
        categoryId = c.id;
        iron = c.needsIroning;
        if (c.slot != Slot.top) canLayer = false;
        if (again) description.clear();
    });
    // The photo may show a person: the server has to cut out the trousers now, not the shirt it saw first.
    if (again) _look(c.slot.name);
  }

  Future<void> _save() async {
    final core = ref.read(coreProvider);
    final ok = await act(context, () async {
      if (categoryId == null) throw const FormatException('Choose what kind of item this is.');
      if (name.text.trim().isEmpty) throw const FormatException('Give the item a name.');
      final cats = await core.categories();
      await core.saveItem(ItemsCompanion.insert(
          id: id, categoryId: categoryId!, name: name.text.trim(), photoPath: photoPath, cutoutPath: Value(cutout), labL: Value(lab[0]), labA: Value(lab[1]), labB: Value(lab[2]),
          tone: tone.name, toneOverridden: Value(toneSet), typeGuess: Value(typeGuess), description: Value(description.text.trim()), canLayer: Value(canLayer), needsIroning: Value(iron),
          fit: Value(cats[categoryId]?.slot == Slot.bottom ? fit : 'regular'), active: Value(active), upload: Value(upload == Upload.done ? Upload.details : upload)));
    });
    if (ok && mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    if (!await confirm(context, 'Remove ${row!.name}?', 'Days that use it get another outfit. Past days stay in your history.', 'Remove') || !mounted) return;
    if (await act(context, () => ref.read(coreProvider).removeItem(id)) && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cats = ref.watch(wardrobeProvider).value?.$2 ?? const {}, c = cats[categoryId], t = Theme.of(context).textTheme;
    return ClothScaffold(
        appBar: AppBar(title: Text(row == null ? 'New item' : 'Edit item'), actions: [if (row != null) IconButton(tooltip: 'Remove', icon: const Icon(Icons.delete_outline), onPressed: _remove)]),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          SizedBox(height: 260, child: Hero(tag: 'item-$id', child: Change(child: Photo(cutout ?? photoPath, key: ValueKey('$cutout $lab'), label: 'The item')))),
          if (looking) const Padding(padding: EdgeInsets.all(16), child: Column(children: [LinearProgressIndicator(), SizedBox(height: 8), Text('Looking at your photo. This takes about half a minute.')])),
          if (note != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Notice(note!, icon: Icons.cloud_off_outlined, actions: [TextButton(onPressed: _look, child: const Text('Try again'))])),
          const SizedBox(height: 16),
          Text(wasGuessed ? 'Kind (my guess, please check)' : 'Kind', style: t.titleSmall), const SizedBox(height: 8),
          Wrap(spacing: 8, children: [for (final x in cats.values) ChoiceChip(label: Text(x.name), selected: x.id == categoryId, onSelected: looking ? null : (_) => _setCategory(x, cats))]),
          const SizedBox(height: 16),
          TextField(controller: name, textCapitalization: TextCapitalization.sentences, maxLength: 60, decoration: const InputDecoration(labelText: 'Name', counterText: '')),
          const SizedBox(height: 16),
          Text('Tone', style: t.titleSmall), const SizedBox(height: 8),
          SegmentedButton<Tone>(
              segments: [for (final x in Tone.values) ButtonSegment(value: x, label: Text(toneName(x)))], selected: {tone},
              onSelectionChanged: (s) => setState(() {
                    tone = s.first;
                    toneSet = true;
                  })),
          const SizedBox(height: 8),
          if (c?.slot != Slot.watch)
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Needs ironing'), value: iron, onChanged: (v) => setState(() => iron = v)),
          if (c?.slot == Slot.watch)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Light (silver) watches go with dark tops, dark (black) ones with light and medium tops. The tone above says which this one is.', style: t.bodyMedium)),
          if (c?.slot == Slot.bottom) ...[
            const SizedBox(height: 8),
            Text('Fit', style: t.titleSmall), const SizedBox(height: 8),
            SegmentedButton<String>(
                segments: [for (final f in fits) ButtonSegment(value: f, label: Text(fitName(f), maxLines: 1, softWrap: false))], selected: {fit}, showSelectedIcon: false, onSelectionChanged: (s) => setState(() => fit = s.first)),
            Padding(padding: const EdgeInsets.only(top: 6, bottom: 4), child: Text(fitHelp(fit), style: t.bodySmall)),
          ],
          if (c?.slot == Slot.top)
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Can be a layer'), subtitle: const Text('Worn open over a T-shirt'), value: canLayer, onChanged: (v) => setState(() => canLayer = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('In use'), subtitle: const Text('Off: in the laundry, broken or out of season'), value: active, onChanged: (v) => setState(() => active = v)),
          const SizedBox(height: 8),
          TextField(controller: description, maxLength: 200, decoration: const InputDecoration(labelText: 'Description for the picture', helperText: 'In English, for example: a navy button-up shirt', counterText: '')),
          const SizedBox(height: 24),
          FilledButton(onPressed: looking ? null : _save, child: const Text('Save')),
        ]));
  }
}

/// The words the server uses for each kind.
const _words = {
  'shirt': 'button-up shirt with collar and front buttons', 'tshirt': 't-shirt', 'sweatshirt': 'crew-neck sweatshirt', 'hoodie': 'hoodie', 'cotton_pants': 'cotton trousers',
  'jeans': 'jeans', 'cargo': 'cargo trousers', 'sneaker': 'sneakers', 'slipper': 'leather slippers', 'boots': 'boots', 'shoes': 'leather shoes', 'watch': 'wristwatch',
};

String fitName(String f) => const {'regular': 'Regular', 'slim': 'Slim', 'straight': 'Straight', 'loose': 'Loose'}[f] ?? f;

String fitHelp(String f) => const {
      'regular': 'Drawn as in the photo of the pants. Change it only if the picture looks wrong.',
      'slim': 'Close to the leg, narrowing to the ankle.',
      'straight': 'The same width from knee to hem.',
      'loose': 'Roomy, wider at the hem.',
    }[f] ?? '';
