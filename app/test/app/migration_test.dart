import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nextfit/data/db.dart';
import 'package:sqlite3/sqlite3.dart';

/// An app from before the fit of pants (schema 1) is updated: every item must survive, and pants get 'regular'.
void main() {
  test('schema 1 to 2 keeps every item and gives them the regular fit', () async {
    final dir = await Directory.systemTemp.createTemp('nextfit_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/old.sqlite');

    // The tables as schema 2 makes them, with the items table as it was in schema 1 (no fit column).
    final fresh = AppDb(NativeDatabase.memory());
    final tables = await fresh.customSelect("SELECT name, sql FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'").get();
    await fresh.close();
    final old = sqlite3.open(file.path);
    for (final t in tables) {
      var sql = t.read<String>('sql');
      if (t.read<String>('name') == 'items') {
        sql = sql.replaceFirst(RegExp(r',\s*"fit" TEXT NOT NULL DEFAULT \x27regular\x27'), '');
        expect(sql.contains('"fit"'), isFalse, reason: 'the old items table has no fit column');
      }
      old.execute(sql);
    }
    old.execute("INSERT INTO items (id, category_id, name, photo_path, tone, description) VALUES ('p1', 'cargos', 'Beige cargos', '/p/1.jpg', 'light', 'beige cargo pants')");
    old.execute("INSERT INTO items (id, category_id, name, photo_path, tone, active) VALUES ('s1', 'shirt', 'Pink shirt', '/p/2.jpg', 'light', 0)");
    old.execute('PRAGMA user_version = 1');
    old.close();

    final db = AppDb(NativeDatabase(file));
    addTearDown(db.close);
    final rows = {for (final r in await db.select(db.items).get()) r.id: r};
    expect(rows.keys, containsAll(['p1', 's1']));
    expect(rows['p1']!.fit, 'regular');
    expect(rows['p1']!.description, 'beige cargo pants');
    expect(rows['s1']!.active, isFalse);
    expect(rows['s1']!.fit, 'regular');
    expect((await db.customSelect('PRAGMA user_version').getSingle()).read<int>('user_version'), 2);
  });
}
