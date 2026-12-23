import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../state/state.dart';
import 'common.dart';
import 'day.dart';

/// This week, one big card per day: swipe between the days, or tap a day dot to jump. Opens on today.
class WeekScreen extends ConsumerStatefulWidget {
  const WeekScreen({super.key});
  @override
  ConsumerState<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends ConsumerState<WeekScreen> {
  PageController? pages;
  int page = 0;

  @override
  void dispose() {
    pages?.dispose();
    super.dispose();
  }

  void go(int n) => pages!.animateToPage(n, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    final week = ref.watch(weekProvider).value, today = day(ref.read(coreProvider).now());
    if (week == null) return const Center(child: CircularProgressIndicator());
    if (pages == null) {
      page = week.indexWhere((d) => d.$1 == today).clamp(0, week.length - 1);
      pages = PageController(initialPage: page);
    }
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Row(children: [
            for (final (n, (date, _, v, _)) in week.indexed) Expanded(child: _Dot(date, today, selected: n == page, empty: v == null, onTap: () => go(n))),
          ])),
      Expanded(
          child: PageView.builder(
              controller: pages, itemCount: week.length,
              onPageChanged: (n) => setState(() => page = n),
              itemBuilder: (_, n) {
                final (date, genre, v, away) = week[n];
                return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 128), children: [Appear(0, child: _Day(date, genre, v, today, away: away))]);
              })),
    ]);
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.date, this.today, {required this.selected, required this.empty, required this.onTap});
  final DateTime date, today;
  final bool selected, empty;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme, now = date == today;
    final ink = selected ? c.onPrimary : (empty ? c.outline : c.onSurface);
    return Semantics(
        button: true, selected: selected, label: dayNames[date.weekday - 1],
        child: ExcludeSemantics(
            child: InkWell(
                borderRadius: BorderRadius.circular(18), onTap: onTap,
                child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                        color: selected ? c.primary : null, borderRadius: BorderRadius.circular(18),
                        border: now && !selected ? Border.all(color: c.primary, width: 2) : null),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(dayNames[date.weekday - 1].substring(0, 3), style: t.textTheme.labelMedium?.copyWith(color: ink)),
                      Text('${date.day}', style: t.textTheme.titleMedium?.copyWith(color: ink)),
                    ])))));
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
    final picture = v?.row.renderPath ?? v?.row.thumbPath;
    return Press(
        child: Opacity(
            opacity: date.isBefore(today) ? 0.65 : 1,
            child: Card(
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28), side: now ? BorderSide(color: c.primary, width: 2) : BorderSide.none),
                child: InkWell(
                    onTap: v == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => DayScreen(date))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
                          child: Row(children: [
                            Expanded(child: Text(now ? 'Today, ${dayNames[date.weekday - 1]}' : dayNames[date.weekday - 1], style: t.textTheme.titleLarge)),
                            Flexible(child: Swatch(genre, genreName(genre))),
                          ])),
                      if (v == null)
                        AspectRatio(
                            aspectRatio: 4 / 5,
                            child: ColoredBox(
                                color: c.surfaceContainerHigh,
                                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Icon(away ? Icons.beach_access_outlined : Icons.calendar_month_outlined, size: 56, color: c.outline),
                                  const SizedBox(height: 12),
                                  Text(away ? 'Away' : 'No outfit', style: t.textTheme.titleMedium?.copyWith(color: c.onSurfaceVariant)),
                                ])))
                      else
                        Hero(
                            tag: 'look-${v.row.id}',
                            child: picture != null ? AspectRatio(aspectRatio: 848 / 1264, child: Photo(picture, fit: BoxFit.cover, label: 'You in this outfit')) : FlatLay(v)),
                      if (v != null)
                        Padding(
                            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(v.look.items.map((i) => i.name).join(' · '), style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
                              if (v.row.status == 'notWorn') Padding(padding: const EdgeInsets.only(top: 6), child: Text('Not worn: free again', style: t.textTheme.labelLarge?.copyWith(color: c.error))),
                              if (v.ironing case final iron? when !iron.done && v.row.status == 'planned')
                                Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [Icon(Icons.iron_outlined, size: 18, color: c.primary), const SizedBox(width: 6), Expanded(child: Text('Needs ironing', style: t.textTheme.labelLarge?.copyWith(color: c.primary)))])),
                            ])),
                    ])))));
  }
}
