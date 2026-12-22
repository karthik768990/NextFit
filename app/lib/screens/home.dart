import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../state/state.dart';
import 'cards.dart';
import 'common.dart';
import 'update.dart';
import 'day.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _plan(BuildContext context, WidgetRef ref) async {
    final core = ref.read(coreProvider);
    if (await act(context, core.planWeek)) await core.db.write('setupDone', 'yes'); // from now on it plans by itself every Sunday
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = ref.watch(homeProvider).value, core = ref.read(coreProvider), t = Theme.of(context);
    if (h == null) return const Center(child: CircularProgressIndicator());
    final tomorrow = day(core.now()) != h.date, d = h.day;
    return RefreshIndicator(
        onRefresh: () => act(context, () async => (await ref.read(syncProvider)())?.run()),
        child: ListView(padding: tabPadding, children: [
          Appear(0, child: Change(child: Align(key: ValueKey(tomorrow), alignment: Alignment.centerLeft, child: Text(tomorrow ? 'Tomorrow' : 'Today', style: t.textTheme.displaySmall)))),
          const SizedBox(height: 6),
          Appear(1, child: Wrap(spacing: 16, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(longDay(h.date), style: t.textTheme.bodyLarge),
            if (d != null) Swatch(byName(Genre.values, d.row.genre, Genre.casual), genreName(byName(Genre.values, d.row.genre, Genre.casual))),
          ])),
          const SizedBox(height: 18),
          if (h.alert != null) ...[
            Notice(h.alert!, icon: Icons.warning_amber, error: true, actions: [TextButton(onPressed: () => _plan(context, ref), child: const Text('Plan again'))]),
            const SizedBox(height: 12),
          ],
          if (h.away case (final from, final to)?) ...[
            Notice(
                from.isAfter(day(core.now())) ? 'Away from ${longDay(from)} to ${longDay(to)}. No outfits or reminders on those days.' : 'You are away until ${longDay(to)}. No outfits or reminders until then.',
                icon: Icons.luggage_outlined,
                actions: [
                  if (!from.isAfter(day(core.now()))) FilledButton(onPressed: () => act(context, core.back, done: 'Welcome back.'), child: const Text("I'm back"))
                  else TextButton(onPressed: () => act(context, core.back), child: const Text('Cancel the holiday')),
                ]),
            const SizedBox(height: 12),
          ],
          if (h.update != null) ...[
            Notice('NextFit ${h.update!.version} is ready.', icon: Icons.system_update, actions: [FilledButton(onPressed: () => startUpdate(context, ref, h.update), child: const Text('Update'))]),
            const SizedBox(height: 12),
          ],
          if (h.problem != null) ...[
            Notice('Server: ${h.problem}', icon: Icons.cloud_off_outlined, error: true, actions: [TextButton(onPressed: () => core.db.write('serverProblem', null), child: const Text('Hide'))]),
            const SizedBox(height: 12),
          ],
          if (ref.watch(missingProvider).value?.isNotEmpty ?? false) ...[
            Notice('NextFit may not run in the background yet. Reminders and new pictures can come late or not at all.', icon: Icons.notifications_off_outlined,
                actions: [FilledButton(onPressed: () => act(context, () => allowBackground(ref)), child: const Text('Allow'))]),
            const SizedBox(height: 12),
          ],
          if (h.suggestion case final Item i?) ...[
            Notice('You have swapped out ${i.name} 5 times. Should it come up less often?', icon: Icons.lightbulb_outline, actions: [
              TextButton(onPressed: () => _answer(ref, i.id, false), child: const Text('No, keep it')),
              FilledButton(onPressed: () => _answer(ref, i.id, true), child: const Text('Yes, less often')),
            ]),
            const SizedBox(height: 12),
          ],
          if (d != null)
            Appear(2, child: DayBody(d))
          else if (h.away case (final from, final to)? when !h.date.isBefore(from) && !h.date.isAfter(to))
            const _Empty(Icons.beach_access_outlined, 'You are away', 'Enjoy the break. Outfits start again the day after you come back.')
          else if (h.date.weekday == DateTime.sunday)
            const _Empty(Icons.weekend_outlined, 'It is your day off', 'The next outfit shows up here on Sunday evening.')
          else ...[
            _Empty(Icons.calendar_month_outlined, h.planned ? 'No outfit for this day' : 'Your week is not planned yet',
                h.planned ? 'Plan again after changing your wardrobe.' : 'Add your clothes first. A full week needs 3 shirts, 3 casual tops, 6 pants (3 of them jeans or cargos) and shoes.'),
            const SizedBox(height: 16),
            if (h.alert == null) Center(child: FilledButton.icon(onPressed: () => _plan(context, ref), icon: const Icon(Icons.auto_awesome), label: const Text('Plan this week'))),
          ],
        ]));
  }

  Future<void> _answer(WidgetRef ref, String id, bool yes) async {
    final core = ref.read(coreProvider), taste = await core.taste();
    taste.answerSuggestion(id, yes);
    await core.saveTaste(taste);
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.icon, this.title, this.text);
  final IconData icon;
  final String title, text;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(children: [
        Appear(1, child: CircleAvatar(radius: 52, backgroundColor: Theme.of(context).colorScheme.primaryContainer, child: Icon(icon, size: 48, color: Theme.of(context).colorScheme.onPrimaryContainer))), const SizedBox(height: 20),
        Text(title, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center), const SizedBox(height: 8), Text(text, textAlign: TextAlign.center),
      ]));
}
