import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../state/state.dart';
import 'common.dart';
import 'day.dart';

class WeekScreen extends ConsumerWidget {
  const WeekScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = ref.watch(weekProvider).value, today = day(ref.read(coreProvider).now());
    if (week == null) return const Center(child: CircularProgressIndicator());
    return ListView(padding: tabPadding, children: [
      for (final (n, (date, genre, v, away)) in week.indexed) Padding(padding: const EdgeInsets.only(bottom: 14), child: Appear(n, child: _Day(date, genre, v, today, away: away))),
    ]);
  }
}

class _Day extends StatelessWidget {
  const _Day(this.date, this.genre, this.v, this.today, {this.away = false});
  final DateTime date, today;
  final bool away;
  final Genre genre;
  final DayView? v;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme, v = this.v, now = date == today;
    return Press(
        child: Opacity(
            opacity: date.isBefore(today) ? 0.65 : 1,
            child: Card(
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: now ? BorderSide(color: c.primary, width: 2) : BorderSide.none),
                child: InkWell(
                    onTap: v == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => DayScreen(date))),
                    child: IntrinsicHeight(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(
                          width: 104,
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 144),
                              child: ColoredBox(
                                  color: c.surfaceContainerHigh,
                                  child: v == null
                                      ? const Photo(null)
                                      : Hero(tag: 'look-${v.row.id}', child: v.row.thumbPath != null ? Photo(v.row.thumbPath, fit: BoxFit.cover) : Padding(padding: const EdgeInsets.all(10), child: Photo(v.photos[v.look.top.id])))))),
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(now ? 'Today, ${dayNames[date.weekday - 1]}' : dayNames[date.weekday - 1], style: t.textTheme.titleLarge),
                                const SizedBox(height: 4),
                                Swatch(genre, genreName(genre)),
                                const SizedBox(height: 8),
                                Text(v == null ? (away ? 'Away' : 'No outfit') : v.look.items.map((i) => i.name).join('\n'), style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
                                if (v != null && v.row.status == 'notWorn') Text('Not worn: free again', style: t.textTheme.labelLarge?.copyWith(color: c.error)),
                                if (v?.ironing case final iron? when !iron.done && v!.row.status == 'planned')
                                  Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [Icon(Icons.iron_outlined, size: 18, color: c.primary), const SizedBox(width: 6), Expanded(child: Text('Needs ironing', style: t.textTheme.labelLarge?.copyWith(color: c.primary)))])),
                              ]))),
                    ]))))));
  }
}
