import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/state.dart';
import 'common.dart';
import 'day.dart';

class WeekScreen extends ConsumerWidget {
  const WeekScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = ref.watch(weekProvider).value, t = Theme.of(context);
    if (week == null) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
      for (final (date, genre, v) in week)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                    onTap: v == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => DayScreen(date))),
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Container(width: 72, height: 104, color: t.colorScheme.surfaceContainerHigh,
                                  child: Photo(v?.row.thumbPath ?? v?.photos[v.look.top.id], fit: v?.row.thumbPath == null ? BoxFit.contain : BoxFit.cover))),
                          const SizedBox(width: 16),
                          Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${dayNames[date.weekday - 1]} · ${genreName(genre)}', style: t.textTheme.titleMedium),
                            const SizedBox(height: 4),
                            Text(v == null ? 'No outfit' : v.look.items.map((i) => i.name).join('\n'), style: t.textTheme.bodyMedium),
                            if (v != null && v.row.status == 'notWorn') Text('Not worn: free again', style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.error)),
                            if (v?.ironing case final iron? when !iron.done && v!.row.status == 'planned') Text(iron.message, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.primary)),
                          ])),
                          if (v != null) const Icon(Icons.chevron_right),
                        ]))))),
    ]);
  }
}
