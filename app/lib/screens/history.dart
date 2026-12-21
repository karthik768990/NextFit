import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../state/state.dart';
import 'common.dart';
import 'day.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final past = ref.watch(historyProvider).value, core = ref.read(coreProvider);
    if (past == null) return const Center(child: CircularProgressIndicator());
    if (past.isEmpty) return const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('Outfits you have worn show up here.', textAlign: TextAlign.center)));
    return ListView.builder(
        padding: tabPadding, itemCount: past.length,
        itemBuilder: (_, n) {
          final v = past[n], notWorn = v.row.status == 'notWorn';
          return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Appear(n, child: Press(child: Card(
                  child: ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DayScreen(v.date))),
                      leading: SizedBox(width: 48, height: 64, child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Hero(tag: 'look-${v.row.id}', child: Photo(v.row.thumbPath ?? v.photos[v.look.top.id], at: v.row.thumbPath == null ? Alignment.center : Alignment.topCenter, fit: v.row.thumbPath == null ? BoxFit.contain : BoxFit.cover)))),
                      title: Text(longDay(v.date)),
                      subtitle: Text('${genreName(byName(Genre.values, v.row.genre, Genre.casual))} · ${v.look.items.map((i) => i.name).join(', ')}${notWorn ? '\nNot worn' : ''}'),
                      trailing: PopupMenuButton<String>(
                          tooltip: 'Rate or correct',
                          onSelected: (x) => act(context, () => switch (x) {
                                'up' => core.thumbs(v.row.date, true),
                                'down' => core.thumbs(v.row.date, false),
                                _ => core.markWorn(v.row.date, x == 'worn'),
                              }, done: 'Saved.'),
                          itemBuilder: (_) => [
                                const PopupMenuItem(value: 'up', child: Text('This top and these pants work')),
                                const PopupMenuItem(value: 'down', child: Text('They do not go together')),
                                PopupMenuItem(value: notWorn ? 'worn' : 'not', child: Text(notWorn ? 'I did wear it' : 'I did not wear it')),
                              ]))))));
        });
  }
}
