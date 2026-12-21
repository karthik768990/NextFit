import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/state.dart';
import 'cards.dart';
import 'common.dart';

class SetupScreen extends ConsumerWidget {
  const SetupScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(settingsProvider).value?['serverSet'] == 'yes', db = ref.read(coreProvider).db;
    return ClothScaffold(
        moving: true,
        appBar: AppBar(title: const Text('Set up NextFit')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          const Text('Three steps. You can skip any of them and come back in Settings.'), const SizedBox(height: 16),
          const Appear(1, child: ServerCard()),
          if (server) Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => restoreFromServer(context, ref), child: const Text('I used NextFit before: restore'))),
          const SizedBox(height: 12), const Appear(2, child: BodyCard()), const SizedBox(height: 12), const Appear(3, child: AlarmCard()), const SizedBox(height: 24),
          FilledButton(onPressed: () => db.write('setupSeen', 'yes'), child: const Text('Continue to my wardrobe')),
        ]));
  }
}
