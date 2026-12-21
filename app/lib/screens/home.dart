import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../state/state.dart';
import 'common.dart';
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
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          Text(tomorrow ? 'Tomorrow' : 'Today', style: t.textTheme.headlineMedium),
          Text([longDay(h.date), if (d != null) genreName(byName(Genre.values, d.row.genre, Genre.casual))].join(' · '), style: t.textTheme.bodyLarge),
          const SizedBox(height: 16),
          if (h.alert != null) ...[
            Notice(h.alert!, icon: Icons.warning_amber, error: true, actions: [TextButton(onPressed: () => _plan(context, ref), child: const Text('Plan again'))]),
            const SizedBox(height: 12),
          ],
          if (h.problem != null) ...[
            Notice('Server: ${h.problem}', icon: Icons.cloud_off_outlined, error: true, actions: [TextButton(onPressed: () => core.db.write('serverProblem', null), child: const Text('Hide'))]),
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
            DayBody(d)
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
        Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline), const SizedBox(height: 16),
        Text(title, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center), const SizedBox(height: 8), Text(text, textAlign: TextAlign.center),
      ]));
}
