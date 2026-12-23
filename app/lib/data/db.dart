import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'db.g.dart';

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get json => text()();
  @override
  Set<Column> get primaryKey => {id};
}

/// The fits a pair of pants can have, in the order the app offers them.
const fits = ['regular', 'slim', 'straight', 'loose'];

/// Upload state of an item. The server needs the photo before it can draw it.
enum Upload { photo, details, done }

@DataClassName('ItemRow')
class Items extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text()();
  TextColumn get name => text()();
  TextColumn get photoPath => text()();
  TextColumn get cutoutPath => text().nullable()();
  RealColumn get labL => real().withDefault(const Constant(50))();
  RealColumn get labA => real().withDefault(const Constant(0))();
  RealColumn get labB => real().withDefault(const Constant(0))();
  TextColumn get tone => text()();
  BoolColumn get toneOverridden => boolean().withDefault(const Constant(false))();
  TextColumn get typeGuess => text().nullable()();
  TextColumn get description => text().withDefault(const Constant(''))();
  BoolColumn get canLayer => boolean().withDefault(const Constant(false))();
  BoolColumn get needsIroning => boolean().withDefault(const Constant(false))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  BoolColumn get removed => boolean().withDefault(const Constant(false))();
  IntColumn get upload => intEnum<Upload>().withDefault(const Constant(0))();

  /// Pants only: how they are drawn. 'regular' draws them as before; also 'slim', 'straight', 'loose' ([fits]).
  TextColumn get fit => text().withDefault(const Constant('regular'))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WeekRow')
class WeekPlans extends Table {
  TextColumn get weekStart => text()();
  TextColumn get startGenre => text()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {weekStart};
}

@DataClassName('OutfitRow')
class Outfits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get date => text()();
  TextColumn get genre => text()();
  TextColumn get topId => text()();
  TextColumn get layerId => text().nullable()();
  TextColumn get bottomId => text()();
  TextColumn get footwearId => text()();
  IntColumn get seed => integer()();

  /// planned, worn, notWorn, flagged, or moved (gone to next week because of a layering request)
  TextColumn get status => text()();
  TextColumn get why => text().withDefault(const Constant(''))();
  IntColumn get thumbs => integer().withDefault(const Constant(0))();
  TextColumn get jobId => text().nullable()();

  /// none, waiting, done, failed
  TextColumn get renderStatus => text().withDefault(const Constant('none'))();
  TextColumn get renderNote => text().withDefault(const Constant(''))();
  TextColumn get renderPath => text().nullable()();
  TextColumn get thumbPath => text().nullable()();
}

/// An outfit that layering moved to a day of next week. Its clothes stay reserved until then.
@DataClassName('ReservedRow')
class Reserved extends Table {
  TextColumn get date => text()();
  TextColumn get fromDate => text()();
  TextColumn get topId => text()();
  TextColumn get bottomId => text()();
  TextColumn get footwearId => text()();
  @override
  Set<Column> get primaryKey => {date};
}

@DataClassName('IroningRow')
class IroningTasks extends Table {
  TextColumn get outfitDate => text()();
  TextColumn get itemIds => text()();
  TextColumn get message => text()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  DateTimeColumn get expiresAt => dateTime()();
  @override
  Set<Column> get primaryKey => {outfitDate};
}

@DataClassName('PairRow')
class PairRatings extends Table {
  TextColumn get topId => text()();
  TextColumn get bottomId => text()();
  IntColumn get rating => integer()();
  @override
  Set<Column> get primaryKey => {topId, bottomId};
}

@DataClassName('KvRow')
class Kv extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Categories, Items, WeekPlans, Outfits, Reserved, IroningTasks, PairRatings, Kv])
class AppDb extends _$AppDb {
  AppDb(super.e);

  /// Alarms and notification buttons run outside the screens, so the file is shared between isolates.
  AppDb.onPhone() : super(driftDatabase(name: 'nextfit', native: const DriftNativeOptions(shareAcrossIsolates: true)));

  @override
  int get schemaVersion => 2;

  /// 1 → 2: the fit of pants. Every older item gets 'regular', so nothing is drawn differently.
  @override
  MigrationStrategy get migration => MigrationStrategy(onUpgrade: (m, from, to) async {
        if (from < 2) await m.addColumn(items, items.fit);
      });

  Future<String?> read(String key) async => (await (select(kv)..where((t) => t.key.equals(key))).getSingleOrNull())?.value;
  Future<void> write(String key, String? value) async => value == null
      ? await (delete(kv)..where((t) => t.key.equals(key))).go()
      : await into(kv).insertOnConflictUpdate(KvCompanion.insert(key: key, value: value));
}
