import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../engine/rules.dart';
import '../state/state.dart';
import 'cards.dart';
import 'common.dart';
import 'update.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kv = ref.watch(settingsProvider).value, cats = ref.watch(wardrobeProvider).value?.$2.values.toList(), core = ref.read(coreProvider), t = Theme.of(context).textTheme;
    if (kv == null || cats == null) return const ClothScaffold(body: Center(child: CircularProgressIndicator()));
    final start = genreOf(core.weekToPlan(), parseDay(kv['anchorMonday']!))!;
    final saved = DateTime.tryParse(kv['lastBackup'] ?? '');
    Widget hour(String key, int fallback) => DropdownButton<int>(
        value: int.tryParse(kv[key] ?? '') ?? fallback, items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')}:00'))],
        onChanged: (h) => act(context, () async {
              await core.db.write(key, '$h');
              await core.refresh();
            }));
    return ClothScaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          const ServerCard(), const SizedBox(height: 12), const BodyCard(), const SizedBox(height: 12), const AlarmCard(), const SizedBox(height: 12), const UpdateCard(), const SizedBox(height: 24),
          Text('Planning', style: t.titleLarge),
          ListTile(
              contentPadding: EdgeInsets.zero, title: const Text('This week starts with'), subtitle: const Text('It switches by itself every week'),
              trailing: SegmentedButton<Genre>(
                  segments: const [ButtonSegment(value: Genre.classic, label: Text('Classic')), ButtonSegment(value: Genre.casual, label: Text('Casual'))], selected: {start}, showSelectedIcon: false,
                  onSelectionChanged: (s) async {
                    if (await confirm(context, 'Change the order?', 'The days from today on get new outfits.', 'Change') && context.mounted) await act(context, () => core.startWith(s.first));
                  })),
          const Text('A week that starts with Classic is light, one that starts with Casual is dark. The sun and moon icon changes it until the week is over.'),
          SwitchListTile(
              contentPadding: EdgeInsets.zero, title: const Text('Change app icon with the day'), subtitle: const Text('Some phones move the icon, or take it off the home screen, when it changes.'),
              value: kv['iconFollowsDay'] != 'no',
              onChanged: (on) => act(context, () async {
                    await core.db.write('iconFollowsDay', on ? null : 'no');
                    await core.refresh();
                  })),
          _DarkTarget(double.tryParse(kv['darkTarget'] ?? '') ?? 0.7),
          const _Holiday(),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Quiet hours'), subtitle: const Text('No ironing reminders'), trailing: Row(mainAxisSize: MainAxisSize.min, children: [hour('quietFrom', 2), const Text('  to  '), hour('quietTo', 6)])),
          const SizedBox(height: 16),
          Text('Pants and shoes per kind of day', style: t.titleMedium),
          for (final c in cats.where((c) => c.slot == Slot.bottom || c.slot == Slot.footwear))
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(c.name),
              Row(mainAxisSize: MainAxisSize.min, children: [
              for (final g in Genre.values)
                Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: FilterChip(
                        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                        showCheckmark: false, label: Text(genreName(g)), selected: c.genres.contains(g),
                        onSelected: (on) => act(context, () => core.saveCategory(Category(c.id, c.name, c.slot, {...c.genres.where((x) => x != g), if (on) g}, needsIroning: c.needsIroning))))),
              ]),
            ]),
          const Text('Used the next time a day is planned.'),
          const SizedBox(height: 24),
          Text('Your data', style: t.titleLarge),
          ListTile(
              contentPadding: EdgeInsets.zero, title: const Text('Automatic backup'),
              subtitle: Text(kv['serverSet'] != 'yes' ? 'Starts when the server is connected.' : saved == null ? 'Starts when your first week is planned.' : 'Saves every change by itself. Last: ${longDay(saved)}, ${TimeOfDay.fromDateTime(saved).format(context)}.'),
              trailing: TextButton(child: const Text('Now'), onPressed: () => act(context, () async {
                    final s = await ref.read(syncProvider)();
                    if (s == null) throw const FormatException('Connect the server first.');
                    await s.backupNow();
                  }, done: 'Backed up.', busy: 'Backing up'))),
          ListTile(
              contentPadding: EdgeInsets.zero, title: const Text("Draw this week's pictures again"), subtitle: const Text('After a server update. The current pictures stay until the new ones are ready.'),
              trailing: const Icon(Icons.brush_outlined),
              onTap: () => act(context, () async {
                    final s = await ref.read(syncProvider)();
                    if (s == null) throw const FormatException('Connect the server first.');
                    await s.drawAgain();
                    await s.run();
                  }, done: 'The pictures are being drawn again. This takes a few minutes each.', busy: 'Asking the server')),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Restore from the server'), trailing: const Icon(Icons.cloud_download_outlined), onTap: () => restoreFromServer(context, ref)),
          ListTile(
              contentPadding: EdgeInsets.zero, title: const Text('Reset what the app learned about my taste'), trailing: const Icon(Icons.restart_alt),
              onTap: () async {
                if (await confirm(context, 'Start learning again?', 'Likes, dislikes and swaps are forgotten. Your clothes and history stay.', 'Forget') && context.mounted) await act(context, core.forgetTaste, done: 'Done.');
              }),
        ]));
  }
}

/// Days away: nothing is planned or reminded, and the clothes of those days stay free.
class _Holiday extends ConsumerWidget {
  const _Holiday();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final away = ref.watch(homeProvider).value?.away, core = ref.read(coreProvider);
    return ListTile(
        contentPadding: EdgeInsets.zero, title: const Text('Holiday'),
        subtitle: Text(away == null ? 'Pause outfits and reminders while you are away' : 'Away ${longDay(away.$1)} to ${longDay(away.$2)}'),
        trailing: away == null
            ? const Icon(Icons.luggage_outlined)
            : TextButton(onPressed: () => act(context, core.back), child: const Text('End')),
        onTap: () async {
          final today = day(core.now());
          final range = await showDateRangePicker(
              context: context, firstDate: today, lastDate: today.add(const Duration(days: 365)), helpText: 'Days away',
              initialDateRange: away == null ? null : DateTimeRange(start: away.$1.isBefore(today) ? today : away.$1, end: away.$2));
          if (range != null && context.mounted) await act(context, () => core.setAway(range.start, range.end), done: 'Enjoy your holiday.');
        });
  }
}

class _DarkTarget extends ConsumerStatefulWidget {
  const _DarkTarget(this.value);
  final double value;
  @override
  ConsumerState<_DarkTarget> createState() => _DarkTargetState();
}

class _DarkTargetState extends ConsumerState<_DarkTarget> {
  late double v = widget.value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 8), Text('Dark tops: about ${(v * 100).round()} %', style: Theme.of(context).textTheme.bodyLarge),
        Slider(value: v, divisions: 10, label: '${(v * 100).round()} %', onChanged: (x) => setState(() => v = x), onChangeEnd: (x) => act(context, () => ref.read(coreProvider).db.write('darkTarget', x.toStringAsFixed(1)))),
      ]);
}
