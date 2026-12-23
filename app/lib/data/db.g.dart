// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'db.dart';

// ignore_for_file: type=lint
class $CategoriesTable extends Categories
    with TableInfo<$CategoriesTable, CategoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CategoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  @override
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, json];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'categories';
  @override
  VerificationContext validateIntegrity(
    Insertable<CategoryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('json')) {
      context.handle(
        _jsonMeta,
        json.isAcceptableOrUnknown(data['json']!, _jsonMeta),
      );
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CategoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CategoryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      json: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}json'],
      )!,
    );
  }

  @override
  $CategoriesTable createAlias(String alias) {
    return $CategoriesTable(attachedDatabase, alias);
  }
}

class CategoryRow extends DataClass implements Insertable<CategoryRow> {
  final String id;
  final String json;
  const CategoryRow({required this.id, required this.json});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['json'] = Variable<String>(json);
    return map;
  }

  CategoriesCompanion toCompanion(bool nullToAbsent) {
    return CategoriesCompanion(id: Value(id), json: Value(json));
  }

  factory CategoryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CategoryRow(
      id: serializer.fromJson<String>(json['id']),
      json: serializer.fromJson<String>(json['json']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'json': serializer.toJson<String>(json),
    };
  }

  CategoryRow copyWith({String? id, String? json}) =>
      CategoryRow(id: id ?? this.id, json: json ?? this.json);
  CategoryRow copyWithCompanion(CategoriesCompanion data) {
    return CategoryRow(
      id: data.id.present ? data.id.value : this.id,
      json: data.json.present ? data.json.value : this.json,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CategoryRow(')
          ..write('id: $id, ')
          ..write('json: $json')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, json);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CategoryRow && other.id == this.id && other.json == this.json);
}

class CategoriesCompanion extends UpdateCompanion<CategoryRow> {
  final Value<String> id;
  final Value<String> json;
  final Value<int> rowid;
  const CategoriesCompanion({
    this.id = const Value.absent(),
    this.json = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CategoriesCompanion.insert({
    required String id,
    required String json,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       json = Value(json);
  static Insertable<CategoryRow> custom({
    Expression<String>? id,
    Expression<String>? json,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (json != null) 'json': json,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CategoriesCompanion copyWith({
    Value<String>? id,
    Value<String>? json,
    Value<int>? rowid,
  }) {
    return CategoriesCompanion(
      id: id ?? this.id,
      json: json ?? this.json,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CategoriesCompanion(')
          ..write('id: $id, ')
          ..write('json: $json, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ItemsTable extends Items with TableInfo<$ItemsTable, ItemRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  @override
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _photoPathMeta = const VerificationMeta(
    'photoPath',
  );
  @override
  late final GeneratedColumn<String> photoPath = GeneratedColumn<String>(
    'photo_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cutoutPathMeta = const VerificationMeta(
    'cutoutPath',
  );
  @override
  late final GeneratedColumn<String> cutoutPath = GeneratedColumn<String>(
    'cutout_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _labLMeta = const VerificationMeta('labL');
  @override
  late final GeneratedColumn<double> labL = GeneratedColumn<double>(
    'lab_l',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(50),
  );
  static const VerificationMeta _labAMeta = const VerificationMeta('labA');
  @override
  late final GeneratedColumn<double> labA = GeneratedColumn<double>(
    'lab_a',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _labBMeta = const VerificationMeta('labB');
  @override
  late final GeneratedColumn<double> labB = GeneratedColumn<double>(
    'lab_b',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _toneMeta = const VerificationMeta('tone');
  @override
  late final GeneratedColumn<String> tone = GeneratedColumn<String>(
    'tone',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _toneOverriddenMeta = const VerificationMeta(
    'toneOverridden',
  );
  @override
  late final GeneratedColumn<bool> toneOverridden = GeneratedColumn<bool>(
    'tone_overridden',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("tone_overridden" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _typeGuessMeta = const VerificationMeta(
    'typeGuess',
  );
  @override
  late final GeneratedColumn<String> typeGuess = GeneratedColumn<String>(
    'type_guess',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _canLayerMeta = const VerificationMeta(
    'canLayer',
  );
  @override
  late final GeneratedColumn<bool> canLayer = GeneratedColumn<bool>(
    'can_layer',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("can_layer" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _needsIroningMeta = const VerificationMeta(
    'needsIroning',
  );
  @override
  late final GeneratedColumn<bool> needsIroning = GeneratedColumn<bool>(
    'needs_ironing',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("needs_ironing" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<bool> active = GeneratedColumn<bool>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _removedMeta = const VerificationMeta(
    'removed',
  );
  @override
  late final GeneratedColumn<bool> removed = GeneratedColumn<bool>(
    'removed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("removed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  late final GeneratedColumnWithTypeConverter<Upload, int> upload =
      GeneratedColumn<int>(
        'upload',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
        defaultValue: const Constant(0),
      ).withConverter<Upload>($ItemsTable.$converterupload);
  static const VerificationMeta _fitMeta = const VerificationMeta('fit');
  @override
  late final GeneratedColumn<String> fit = GeneratedColumn<String>(
    'fit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('regular'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    categoryId,
    name,
    photoPath,
    cutoutPath,
    labL,
    labA,
    labB,
    tone,
    toneOverridden,
    typeGuess,
    description,
    canLayer,
    needsIroning,
    active,
    removed,
    upload,
    fit,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'items';
  @override
  VerificationContext validateIntegrity(
    Insertable<ItemRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('photo_path')) {
      context.handle(
        _photoPathMeta,
        photoPath.isAcceptableOrUnknown(data['photo_path']!, _photoPathMeta),
      );
    } else if (isInserting) {
      context.missing(_photoPathMeta);
    }
    if (data.containsKey('cutout_path')) {
      context.handle(
        _cutoutPathMeta,
        cutoutPath.isAcceptableOrUnknown(data['cutout_path']!, _cutoutPathMeta),
      );
    }
    if (data.containsKey('lab_l')) {
      context.handle(
        _labLMeta,
        labL.isAcceptableOrUnknown(data['lab_l']!, _labLMeta),
      );
    }
    if (data.containsKey('lab_a')) {
      context.handle(
        _labAMeta,
        labA.isAcceptableOrUnknown(data['lab_a']!, _labAMeta),
      );
    }
    if (data.containsKey('lab_b')) {
      context.handle(
        _labBMeta,
        labB.isAcceptableOrUnknown(data['lab_b']!, _labBMeta),
      );
    }
    if (data.containsKey('tone')) {
      context.handle(
        _toneMeta,
        tone.isAcceptableOrUnknown(data['tone']!, _toneMeta),
      );
    } else if (isInserting) {
      context.missing(_toneMeta);
    }
    if (data.containsKey('tone_overridden')) {
      context.handle(
        _toneOverriddenMeta,
        toneOverridden.isAcceptableOrUnknown(
          data['tone_overridden']!,
          _toneOverriddenMeta,
        ),
      );
    }
    if (data.containsKey('type_guess')) {
      context.handle(
        _typeGuessMeta,
        typeGuess.isAcceptableOrUnknown(data['type_guess']!, _typeGuessMeta),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('can_layer')) {
      context.handle(
        _canLayerMeta,
        canLayer.isAcceptableOrUnknown(data['can_layer']!, _canLayerMeta),
      );
    }
    if (data.containsKey('needs_ironing')) {
      context.handle(
        _needsIroningMeta,
        needsIroning.isAcceptableOrUnknown(
          data['needs_ironing']!,
          _needsIroningMeta,
        ),
      );
    }
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    }
    if (data.containsKey('removed')) {
      context.handle(
        _removedMeta,
        removed.isAcceptableOrUnknown(data['removed']!, _removedMeta),
      );
    }
    if (data.containsKey('fit')) {
      context.handle(
        _fitMeta,
        fit.isAcceptableOrUnknown(data['fit']!, _fitMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ItemRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ItemRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      photoPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_path'],
      )!,
      cutoutPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cutout_path'],
      ),
      labL: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lab_l'],
      )!,
      labA: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lab_a'],
      )!,
      labB: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lab_b'],
      )!,
      tone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tone'],
      )!,
      toneOverridden: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}tone_overridden'],
      )!,
      typeGuess: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type_guess'],
      ),
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      canLayer: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}can_layer'],
      )!,
      needsIroning: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}needs_ironing'],
      )!,
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}active'],
      )!,
      removed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}removed'],
      )!,
      upload: $ItemsTable.$converterupload.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}upload'],
        )!,
      ),
      fit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fit'],
      )!,
    );
  }

  @override
  $ItemsTable createAlias(String alias) {
    return $ItemsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<Upload, int, int> $converterupload =
      const EnumIndexConverter<Upload>(Upload.values);
}

class ItemRow extends DataClass implements Insertable<ItemRow> {
  final String id;
  final String categoryId;
  final String name;
  final String photoPath;
  final String? cutoutPath;
  final double labL;
  final double labA;
  final double labB;
  final String tone;
  final bool toneOverridden;
  final String? typeGuess;
  final String description;
  final bool canLayer;
  final bool needsIroning;
  final bool active;
  final bool removed;
  final Upload upload;

  /// Pants only: how they are drawn. 'regular' draws them as before; also 'slim', 'straight', 'loose' ([fits]).
  final String fit;
  const ItemRow({
    required this.id,
    required this.categoryId,
    required this.name,
    required this.photoPath,
    this.cutoutPath,
    required this.labL,
    required this.labA,
    required this.labB,
    required this.tone,
    required this.toneOverridden,
    this.typeGuess,
    required this.description,
    required this.canLayer,
    required this.needsIroning,
    required this.active,
    required this.removed,
    required this.upload,
    required this.fit,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['category_id'] = Variable<String>(categoryId);
    map['name'] = Variable<String>(name);
    map['photo_path'] = Variable<String>(photoPath);
    if (!nullToAbsent || cutoutPath != null) {
      map['cutout_path'] = Variable<String>(cutoutPath);
    }
    map['lab_l'] = Variable<double>(labL);
    map['lab_a'] = Variable<double>(labA);
    map['lab_b'] = Variable<double>(labB);
    map['tone'] = Variable<String>(tone);
    map['tone_overridden'] = Variable<bool>(toneOverridden);
    if (!nullToAbsent || typeGuess != null) {
      map['type_guess'] = Variable<String>(typeGuess);
    }
    map['description'] = Variable<String>(description);
    map['can_layer'] = Variable<bool>(canLayer);
    map['needs_ironing'] = Variable<bool>(needsIroning);
    map['active'] = Variable<bool>(active);
    map['removed'] = Variable<bool>(removed);
    {
      map['upload'] = Variable<int>($ItemsTable.$converterupload.toSql(upload));
    }
    map['fit'] = Variable<String>(fit);
    return map;
  }

  ItemsCompanion toCompanion(bool nullToAbsent) {
    return ItemsCompanion(
      id: Value(id),
      categoryId: Value(categoryId),
      name: Value(name),
      photoPath: Value(photoPath),
      cutoutPath: cutoutPath == null && nullToAbsent
          ? const Value.absent()
          : Value(cutoutPath),
      labL: Value(labL),
      labA: Value(labA),
      labB: Value(labB),
      tone: Value(tone),
      toneOverridden: Value(toneOverridden),
      typeGuess: typeGuess == null && nullToAbsent
          ? const Value.absent()
          : Value(typeGuess),
      description: Value(description),
      canLayer: Value(canLayer),
      needsIroning: Value(needsIroning),
      active: Value(active),
      removed: Value(removed),
      upload: Value(upload),
      fit: Value(fit),
    );
  }

  factory ItemRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ItemRow(
      id: serializer.fromJson<String>(json['id']),
      categoryId: serializer.fromJson<String>(json['categoryId']),
      name: serializer.fromJson<String>(json['name']),
      photoPath: serializer.fromJson<String>(json['photoPath']),
      cutoutPath: serializer.fromJson<String?>(json['cutoutPath']),
      labL: serializer.fromJson<double>(json['labL']),
      labA: serializer.fromJson<double>(json['labA']),
      labB: serializer.fromJson<double>(json['labB']),
      tone: serializer.fromJson<String>(json['tone']),
      toneOverridden: serializer.fromJson<bool>(json['toneOverridden']),
      typeGuess: serializer.fromJson<String?>(json['typeGuess']),
      description: serializer.fromJson<String>(json['description']),
      canLayer: serializer.fromJson<bool>(json['canLayer']),
      needsIroning: serializer.fromJson<bool>(json['needsIroning']),
      active: serializer.fromJson<bool>(json['active']),
      removed: serializer.fromJson<bool>(json['removed']),
      upload: $ItemsTable.$converterupload.fromJson(
        serializer.fromJson<int>(json['upload']),
      ),
      fit: serializer.fromJson<String>(json['fit']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'categoryId': serializer.toJson<String>(categoryId),
      'name': serializer.toJson<String>(name),
      'photoPath': serializer.toJson<String>(photoPath),
      'cutoutPath': serializer.toJson<String?>(cutoutPath),
      'labL': serializer.toJson<double>(labL),
      'labA': serializer.toJson<double>(labA),
      'labB': serializer.toJson<double>(labB),
      'tone': serializer.toJson<String>(tone),
      'toneOverridden': serializer.toJson<bool>(toneOverridden),
      'typeGuess': serializer.toJson<String?>(typeGuess),
      'description': serializer.toJson<String>(description),
      'canLayer': serializer.toJson<bool>(canLayer),
      'needsIroning': serializer.toJson<bool>(needsIroning),
      'active': serializer.toJson<bool>(active),
      'removed': serializer.toJson<bool>(removed),
      'upload': serializer.toJson<int>(
        $ItemsTable.$converterupload.toJson(upload),
      ),
      'fit': serializer.toJson<String>(fit),
    };
  }

  ItemRow copyWith({
    String? id,
    String? categoryId,
    String? name,
    String? photoPath,
    Value<String?> cutoutPath = const Value.absent(),
    double? labL,
    double? labA,
    double? labB,
    String? tone,
    bool? toneOverridden,
    Value<String?> typeGuess = const Value.absent(),
    String? description,
    bool? canLayer,
    bool? needsIroning,
    bool? active,
    bool? removed,
    Upload? upload,
    String? fit,
  }) => ItemRow(
    id: id ?? this.id,
    categoryId: categoryId ?? this.categoryId,
    name: name ?? this.name,
    photoPath: photoPath ?? this.photoPath,
    cutoutPath: cutoutPath.present ? cutoutPath.value : this.cutoutPath,
    labL: labL ?? this.labL,
    labA: labA ?? this.labA,
    labB: labB ?? this.labB,
    tone: tone ?? this.tone,
    toneOverridden: toneOverridden ?? this.toneOverridden,
    typeGuess: typeGuess.present ? typeGuess.value : this.typeGuess,
    description: description ?? this.description,
    canLayer: canLayer ?? this.canLayer,
    needsIroning: needsIroning ?? this.needsIroning,
    active: active ?? this.active,
    removed: removed ?? this.removed,
    upload: upload ?? this.upload,
    fit: fit ?? this.fit,
  );
  ItemRow copyWithCompanion(ItemsCompanion data) {
    return ItemRow(
      id: data.id.present ? data.id.value : this.id,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      name: data.name.present ? data.name.value : this.name,
      photoPath: data.photoPath.present ? data.photoPath.value : this.photoPath,
      cutoutPath: data.cutoutPath.present
          ? data.cutoutPath.value
          : this.cutoutPath,
      labL: data.labL.present ? data.labL.value : this.labL,
      labA: data.labA.present ? data.labA.value : this.labA,
      labB: data.labB.present ? data.labB.value : this.labB,
      tone: data.tone.present ? data.tone.value : this.tone,
      toneOverridden: data.toneOverridden.present
          ? data.toneOverridden.value
          : this.toneOverridden,
      typeGuess: data.typeGuess.present ? data.typeGuess.value : this.typeGuess,
      description: data.description.present
          ? data.description.value
          : this.description,
      canLayer: data.canLayer.present ? data.canLayer.value : this.canLayer,
      needsIroning: data.needsIroning.present
          ? data.needsIroning.value
          : this.needsIroning,
      active: data.active.present ? data.active.value : this.active,
      removed: data.removed.present ? data.removed.value : this.removed,
      upload: data.upload.present ? data.upload.value : this.upload,
      fit: data.fit.present ? data.fit.value : this.fit,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ItemRow(')
          ..write('id: $id, ')
          ..write('categoryId: $categoryId, ')
          ..write('name: $name, ')
          ..write('photoPath: $photoPath, ')
          ..write('cutoutPath: $cutoutPath, ')
          ..write('labL: $labL, ')
          ..write('labA: $labA, ')
          ..write('labB: $labB, ')
          ..write('tone: $tone, ')
          ..write('toneOverridden: $toneOverridden, ')
          ..write('typeGuess: $typeGuess, ')
          ..write('description: $description, ')
          ..write('canLayer: $canLayer, ')
          ..write('needsIroning: $needsIroning, ')
          ..write('active: $active, ')
          ..write('removed: $removed, ')
          ..write('upload: $upload, ')
          ..write('fit: $fit')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    categoryId,
    name,
    photoPath,
    cutoutPath,
    labL,
    labA,
    labB,
    tone,
    toneOverridden,
    typeGuess,
    description,
    canLayer,
    needsIroning,
    active,
    removed,
    upload,
    fit,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ItemRow &&
          other.id == this.id &&
          other.categoryId == this.categoryId &&
          other.name == this.name &&
          other.photoPath == this.photoPath &&
          other.cutoutPath == this.cutoutPath &&
          other.labL == this.labL &&
          other.labA == this.labA &&
          other.labB == this.labB &&
          other.tone == this.tone &&
          other.toneOverridden == this.toneOverridden &&
          other.typeGuess == this.typeGuess &&
          other.description == this.description &&
          other.canLayer == this.canLayer &&
          other.needsIroning == this.needsIroning &&
          other.active == this.active &&
          other.removed == this.removed &&
          other.upload == this.upload &&
          other.fit == this.fit);
}

class ItemsCompanion extends UpdateCompanion<ItemRow> {
  final Value<String> id;
  final Value<String> categoryId;
  final Value<String> name;
  final Value<String> photoPath;
  final Value<String?> cutoutPath;
  final Value<double> labL;
  final Value<double> labA;
  final Value<double> labB;
  final Value<String> tone;
  final Value<bool> toneOverridden;
  final Value<String?> typeGuess;
  final Value<String> description;
  final Value<bool> canLayer;
  final Value<bool> needsIroning;
  final Value<bool> active;
  final Value<bool> removed;
  final Value<Upload> upload;
  final Value<String> fit;
  final Value<int> rowid;
  const ItemsCompanion({
    this.id = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.name = const Value.absent(),
    this.photoPath = const Value.absent(),
    this.cutoutPath = const Value.absent(),
    this.labL = const Value.absent(),
    this.labA = const Value.absent(),
    this.labB = const Value.absent(),
    this.tone = const Value.absent(),
    this.toneOverridden = const Value.absent(),
    this.typeGuess = const Value.absent(),
    this.description = const Value.absent(),
    this.canLayer = const Value.absent(),
    this.needsIroning = const Value.absent(),
    this.active = const Value.absent(),
    this.removed = const Value.absent(),
    this.upload = const Value.absent(),
    this.fit = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ItemsCompanion.insert({
    required String id,
    required String categoryId,
    required String name,
    required String photoPath,
    this.cutoutPath = const Value.absent(),
    this.labL = const Value.absent(),
    this.labA = const Value.absent(),
    this.labB = const Value.absent(),
    required String tone,
    this.toneOverridden = const Value.absent(),
    this.typeGuess = const Value.absent(),
    this.description = const Value.absent(),
    this.canLayer = const Value.absent(),
    this.needsIroning = const Value.absent(),
    this.active = const Value.absent(),
    this.removed = const Value.absent(),
    this.upload = const Value.absent(),
    this.fit = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       categoryId = Value(categoryId),
       name = Value(name),
       photoPath = Value(photoPath),
       tone = Value(tone);
  static Insertable<ItemRow> custom({
    Expression<String>? id,
    Expression<String>? categoryId,
    Expression<String>? name,
    Expression<String>? photoPath,
    Expression<String>? cutoutPath,
    Expression<double>? labL,
    Expression<double>? labA,
    Expression<double>? labB,
    Expression<String>? tone,
    Expression<bool>? toneOverridden,
    Expression<String>? typeGuess,
    Expression<String>? description,
    Expression<bool>? canLayer,
    Expression<bool>? needsIroning,
    Expression<bool>? active,
    Expression<bool>? removed,
    Expression<int>? upload,
    Expression<String>? fit,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (categoryId != null) 'category_id': categoryId,
      if (name != null) 'name': name,
      if (photoPath != null) 'photo_path': photoPath,
      if (cutoutPath != null) 'cutout_path': cutoutPath,
      if (labL != null) 'lab_l': labL,
      if (labA != null) 'lab_a': labA,
      if (labB != null) 'lab_b': labB,
      if (tone != null) 'tone': tone,
      if (toneOverridden != null) 'tone_overridden': toneOverridden,
      if (typeGuess != null) 'type_guess': typeGuess,
      if (description != null) 'description': description,
      if (canLayer != null) 'can_layer': canLayer,
      if (needsIroning != null) 'needs_ironing': needsIroning,
      if (active != null) 'active': active,
      if (removed != null) 'removed': removed,
      if (upload != null) 'upload': upload,
      if (fit != null) 'fit': fit,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ItemsCompanion copyWith({
    Value<String>? id,
    Value<String>? categoryId,
    Value<String>? name,
    Value<String>? photoPath,
    Value<String?>? cutoutPath,
    Value<double>? labL,
    Value<double>? labA,
    Value<double>? labB,
    Value<String>? tone,
    Value<bool>? toneOverridden,
    Value<String?>? typeGuess,
    Value<String>? description,
    Value<bool>? canLayer,
    Value<bool>? needsIroning,
    Value<bool>? active,
    Value<bool>? removed,
    Value<Upload>? upload,
    Value<String>? fit,
    Value<int>? rowid,
  }) {
    return ItemsCompanion(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      name: name ?? this.name,
      photoPath: photoPath ?? this.photoPath,
      cutoutPath: cutoutPath ?? this.cutoutPath,
      labL: labL ?? this.labL,
      labA: labA ?? this.labA,
      labB: labB ?? this.labB,
      tone: tone ?? this.tone,
      toneOverridden: toneOverridden ?? this.toneOverridden,
      typeGuess: typeGuess ?? this.typeGuess,
      description: description ?? this.description,
      canLayer: canLayer ?? this.canLayer,
      needsIroning: needsIroning ?? this.needsIroning,
      active: active ?? this.active,
      removed: removed ?? this.removed,
      upload: upload ?? this.upload,
      fit: fit ?? this.fit,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<String>(categoryId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (photoPath.present) {
      map['photo_path'] = Variable<String>(photoPath.value);
    }
    if (cutoutPath.present) {
      map['cutout_path'] = Variable<String>(cutoutPath.value);
    }
    if (labL.present) {
      map['lab_l'] = Variable<double>(labL.value);
    }
    if (labA.present) {
      map['lab_a'] = Variable<double>(labA.value);
    }
    if (labB.present) {
      map['lab_b'] = Variable<double>(labB.value);
    }
    if (tone.present) {
      map['tone'] = Variable<String>(tone.value);
    }
    if (toneOverridden.present) {
      map['tone_overridden'] = Variable<bool>(toneOverridden.value);
    }
    if (typeGuess.present) {
      map['type_guess'] = Variable<String>(typeGuess.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (canLayer.present) {
      map['can_layer'] = Variable<bool>(canLayer.value);
    }
    if (needsIroning.present) {
      map['needs_ironing'] = Variable<bool>(needsIroning.value);
    }
    if (active.present) {
      map['active'] = Variable<bool>(active.value);
    }
    if (removed.present) {
      map['removed'] = Variable<bool>(removed.value);
    }
    if (upload.present) {
      map['upload'] = Variable<int>(
        $ItemsTable.$converterupload.toSql(upload.value),
      );
    }
    if (fit.present) {
      map['fit'] = Variable<String>(fit.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ItemsCompanion(')
          ..write('id: $id, ')
          ..write('categoryId: $categoryId, ')
          ..write('name: $name, ')
          ..write('photoPath: $photoPath, ')
          ..write('cutoutPath: $cutoutPath, ')
          ..write('labL: $labL, ')
          ..write('labA: $labA, ')
          ..write('labB: $labB, ')
          ..write('tone: $tone, ')
          ..write('toneOverridden: $toneOverridden, ')
          ..write('typeGuess: $typeGuess, ')
          ..write('description: $description, ')
          ..write('canLayer: $canLayer, ')
          ..write('needsIroning: $needsIroning, ')
          ..write('active: $active, ')
          ..write('removed: $removed, ')
          ..write('upload: $upload, ')
          ..write('fit: $fit, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WeekPlansTable extends WeekPlans
    with TableInfo<$WeekPlansTable, WeekRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WeekPlansTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _weekStartMeta = const VerificationMeta(
    'weekStart',
  );
  @override
  late final GeneratedColumn<String> weekStart = GeneratedColumn<String>(
    'week_start',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startGenreMeta = const VerificationMeta(
    'startGenre',
  );
  @override
  late final GeneratedColumn<String> startGenre = GeneratedColumn<String>(
    'start_genre',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [weekStart, startGenre, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'week_plans';
  @override
  VerificationContext validateIntegrity(
    Insertable<WeekRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('week_start')) {
      context.handle(
        _weekStartMeta,
        weekStart.isAcceptableOrUnknown(data['week_start']!, _weekStartMeta),
      );
    } else if (isInserting) {
      context.missing(_weekStartMeta);
    }
    if (data.containsKey('start_genre')) {
      context.handle(
        _startGenreMeta,
        startGenre.isAcceptableOrUnknown(data['start_genre']!, _startGenreMeta),
      );
    } else if (isInserting) {
      context.missing(_startGenreMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {weekStart};
  @override
  WeekRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WeekRow(
      weekStart: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}week_start'],
      )!,
      startGenre: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}start_genre'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $WeekPlansTable createAlias(String alias) {
    return $WeekPlansTable(attachedDatabase, alias);
  }
}

class WeekRow extends DataClass implements Insertable<WeekRow> {
  final String weekStart;
  final String startGenre;
  final DateTime createdAt;
  const WeekRow({
    required this.weekStart,
    required this.startGenre,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['week_start'] = Variable<String>(weekStart);
    map['start_genre'] = Variable<String>(startGenre);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  WeekPlansCompanion toCompanion(bool nullToAbsent) {
    return WeekPlansCompanion(
      weekStart: Value(weekStart),
      startGenre: Value(startGenre),
      createdAt: Value(createdAt),
    );
  }

  factory WeekRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WeekRow(
      weekStart: serializer.fromJson<String>(json['weekStart']),
      startGenre: serializer.fromJson<String>(json['startGenre']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'weekStart': serializer.toJson<String>(weekStart),
      'startGenre': serializer.toJson<String>(startGenre),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  WeekRow copyWith({
    String? weekStart,
    String? startGenre,
    DateTime? createdAt,
  }) => WeekRow(
    weekStart: weekStart ?? this.weekStart,
    startGenre: startGenre ?? this.startGenre,
    createdAt: createdAt ?? this.createdAt,
  );
  WeekRow copyWithCompanion(WeekPlansCompanion data) {
    return WeekRow(
      weekStart: data.weekStart.present ? data.weekStart.value : this.weekStart,
      startGenre: data.startGenre.present
          ? data.startGenre.value
          : this.startGenre,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WeekRow(')
          ..write('weekStart: $weekStart, ')
          ..write('startGenre: $startGenre, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(weekStart, startGenre, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WeekRow &&
          other.weekStart == this.weekStart &&
          other.startGenre == this.startGenre &&
          other.createdAt == this.createdAt);
}

class WeekPlansCompanion extends UpdateCompanion<WeekRow> {
  final Value<String> weekStart;
  final Value<String> startGenre;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const WeekPlansCompanion({
    this.weekStart = const Value.absent(),
    this.startGenre = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WeekPlansCompanion.insert({
    required String weekStart,
    required String startGenre,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : weekStart = Value(weekStart),
       startGenre = Value(startGenre),
       createdAt = Value(createdAt);
  static Insertable<WeekRow> custom({
    Expression<String>? weekStart,
    Expression<String>? startGenre,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (weekStart != null) 'week_start': weekStart,
      if (startGenre != null) 'start_genre': startGenre,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WeekPlansCompanion copyWith({
    Value<String>? weekStart,
    Value<String>? startGenre,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return WeekPlansCompanion(
      weekStart: weekStart ?? this.weekStart,
      startGenre: startGenre ?? this.startGenre,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (weekStart.present) {
      map['week_start'] = Variable<String>(weekStart.value);
    }
    if (startGenre.present) {
      map['start_genre'] = Variable<String>(startGenre.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WeekPlansCompanion(')
          ..write('weekStart: $weekStart, ')
          ..write('startGenre: $startGenre, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OutfitsTable extends Outfits with TableInfo<$OutfitsTable, OutfitRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OutfitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _genreMeta = const VerificationMeta('genre');
  @override
  late final GeneratedColumn<String> genre = GeneratedColumn<String>(
    'genre',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _topIdMeta = const VerificationMeta('topId');
  @override
  late final GeneratedColumn<String> topId = GeneratedColumn<String>(
    'top_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _layerIdMeta = const VerificationMeta(
    'layerId',
  );
  @override
  late final GeneratedColumn<String> layerId = GeneratedColumn<String>(
    'layer_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bottomIdMeta = const VerificationMeta(
    'bottomId',
  );
  @override
  late final GeneratedColumn<String> bottomId = GeneratedColumn<String>(
    'bottom_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _footwearIdMeta = const VerificationMeta(
    'footwearId',
  );
  @override
  late final GeneratedColumn<String> footwearId = GeneratedColumn<String>(
    'footwear_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seedMeta = const VerificationMeta('seed');
  @override
  late final GeneratedColumn<int> seed = GeneratedColumn<int>(
    'seed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _whyMeta = const VerificationMeta('why');
  @override
  late final GeneratedColumn<String> why = GeneratedColumn<String>(
    'why',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _thumbsMeta = const VerificationMeta('thumbs');
  @override
  late final GeneratedColumn<int> thumbs = GeneratedColumn<int>(
    'thumbs',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _jobIdMeta = const VerificationMeta('jobId');
  @override
  late final GeneratedColumn<String> jobId = GeneratedColumn<String>(
    'job_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _renderStatusMeta = const VerificationMeta(
    'renderStatus',
  );
  @override
  late final GeneratedColumn<String> renderStatus = GeneratedColumn<String>(
    'render_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('none'),
  );
  static const VerificationMeta _renderNoteMeta = const VerificationMeta(
    'renderNote',
  );
  @override
  late final GeneratedColumn<String> renderNote = GeneratedColumn<String>(
    'render_note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _renderPathMeta = const VerificationMeta(
    'renderPath',
  );
  @override
  late final GeneratedColumn<String> renderPath = GeneratedColumn<String>(
    'render_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _thumbPathMeta = const VerificationMeta(
    'thumbPath',
  );
  @override
  late final GeneratedColumn<String> thumbPath = GeneratedColumn<String>(
    'thumb_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    date,
    genre,
    topId,
    layerId,
    bottomId,
    footwearId,
    seed,
    status,
    why,
    thumbs,
    jobId,
    renderStatus,
    renderNote,
    renderPath,
    thumbPath,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outfits';
  @override
  VerificationContext validateIntegrity(
    Insertable<OutfitRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('genre')) {
      context.handle(
        _genreMeta,
        genre.isAcceptableOrUnknown(data['genre']!, _genreMeta),
      );
    } else if (isInserting) {
      context.missing(_genreMeta);
    }
    if (data.containsKey('top_id')) {
      context.handle(
        _topIdMeta,
        topId.isAcceptableOrUnknown(data['top_id']!, _topIdMeta),
      );
    } else if (isInserting) {
      context.missing(_topIdMeta);
    }
    if (data.containsKey('layer_id')) {
      context.handle(
        _layerIdMeta,
        layerId.isAcceptableOrUnknown(data['layer_id']!, _layerIdMeta),
      );
    }
    if (data.containsKey('bottom_id')) {
      context.handle(
        _bottomIdMeta,
        bottomId.isAcceptableOrUnknown(data['bottom_id']!, _bottomIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bottomIdMeta);
    }
    if (data.containsKey('footwear_id')) {
      context.handle(
        _footwearIdMeta,
        footwearId.isAcceptableOrUnknown(data['footwear_id']!, _footwearIdMeta),
      );
    } else if (isInserting) {
      context.missing(_footwearIdMeta);
    }
    if (data.containsKey('seed')) {
      context.handle(
        _seedMeta,
        seed.isAcceptableOrUnknown(data['seed']!, _seedMeta),
      );
    } else if (isInserting) {
      context.missing(_seedMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('why')) {
      context.handle(
        _whyMeta,
        why.isAcceptableOrUnknown(data['why']!, _whyMeta),
      );
    }
    if (data.containsKey('thumbs')) {
      context.handle(
        _thumbsMeta,
        thumbs.isAcceptableOrUnknown(data['thumbs']!, _thumbsMeta),
      );
    }
    if (data.containsKey('job_id')) {
      context.handle(
        _jobIdMeta,
        jobId.isAcceptableOrUnknown(data['job_id']!, _jobIdMeta),
      );
    }
    if (data.containsKey('render_status')) {
      context.handle(
        _renderStatusMeta,
        renderStatus.isAcceptableOrUnknown(
          data['render_status']!,
          _renderStatusMeta,
        ),
      );
    }
    if (data.containsKey('render_note')) {
      context.handle(
        _renderNoteMeta,
        renderNote.isAcceptableOrUnknown(data['render_note']!, _renderNoteMeta),
      );
    }
    if (data.containsKey('render_path')) {
      context.handle(
        _renderPathMeta,
        renderPath.isAcceptableOrUnknown(data['render_path']!, _renderPathMeta),
      );
    }
    if (data.containsKey('thumb_path')) {
      context.handle(
        _thumbPathMeta,
        thumbPath.isAcceptableOrUnknown(data['thumb_path']!, _thumbPathMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  OutfitRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OutfitRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      date: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date'],
      )!,
      genre: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}genre'],
      )!,
      topId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}top_id'],
      )!,
      layerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}layer_id'],
      ),
      bottomId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bottom_id'],
      )!,
      footwearId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}footwear_id'],
      )!,
      seed: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seed'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      why: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}why'],
      )!,
      thumbs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}thumbs'],
      )!,
      jobId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}job_id'],
      ),
      renderStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}render_status'],
      )!,
      renderNote: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}render_note'],
      )!,
      renderPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}render_path'],
      ),
      thumbPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumb_path'],
      ),
    );
  }

  @override
  $OutfitsTable createAlias(String alias) {
    return $OutfitsTable(attachedDatabase, alias);
  }
}

class OutfitRow extends DataClass implements Insertable<OutfitRow> {
  final int id;
  final String date;
  final String genre;
  final String topId;
  final String? layerId;
  final String bottomId;
  final String footwearId;
  final int seed;

  /// planned, worn, notWorn, flagged, or moved (gone to next week because of a layering request)
  final String status;
  final String why;
  final int thumbs;
  final String? jobId;

  /// none, waiting, done, failed
  final String renderStatus;
  final String renderNote;
  final String? renderPath;
  final String? thumbPath;
  const OutfitRow({
    required this.id,
    required this.date,
    required this.genre,
    required this.topId,
    this.layerId,
    required this.bottomId,
    required this.footwearId,
    required this.seed,
    required this.status,
    required this.why,
    required this.thumbs,
    this.jobId,
    required this.renderStatus,
    required this.renderNote,
    this.renderPath,
    this.thumbPath,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['date'] = Variable<String>(date);
    map['genre'] = Variable<String>(genre);
    map['top_id'] = Variable<String>(topId);
    if (!nullToAbsent || layerId != null) {
      map['layer_id'] = Variable<String>(layerId);
    }
    map['bottom_id'] = Variable<String>(bottomId);
    map['footwear_id'] = Variable<String>(footwearId);
    map['seed'] = Variable<int>(seed);
    map['status'] = Variable<String>(status);
    map['why'] = Variable<String>(why);
    map['thumbs'] = Variable<int>(thumbs);
    if (!nullToAbsent || jobId != null) {
      map['job_id'] = Variable<String>(jobId);
    }
    map['render_status'] = Variable<String>(renderStatus);
    map['render_note'] = Variable<String>(renderNote);
    if (!nullToAbsent || renderPath != null) {
      map['render_path'] = Variable<String>(renderPath);
    }
    if (!nullToAbsent || thumbPath != null) {
      map['thumb_path'] = Variable<String>(thumbPath);
    }
    return map;
  }

  OutfitsCompanion toCompanion(bool nullToAbsent) {
    return OutfitsCompanion(
      id: Value(id),
      date: Value(date),
      genre: Value(genre),
      topId: Value(topId),
      layerId: layerId == null && nullToAbsent
          ? const Value.absent()
          : Value(layerId),
      bottomId: Value(bottomId),
      footwearId: Value(footwearId),
      seed: Value(seed),
      status: Value(status),
      why: Value(why),
      thumbs: Value(thumbs),
      jobId: jobId == null && nullToAbsent
          ? const Value.absent()
          : Value(jobId),
      renderStatus: Value(renderStatus),
      renderNote: Value(renderNote),
      renderPath: renderPath == null && nullToAbsent
          ? const Value.absent()
          : Value(renderPath),
      thumbPath: thumbPath == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbPath),
    );
  }

  factory OutfitRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OutfitRow(
      id: serializer.fromJson<int>(json['id']),
      date: serializer.fromJson<String>(json['date']),
      genre: serializer.fromJson<String>(json['genre']),
      topId: serializer.fromJson<String>(json['topId']),
      layerId: serializer.fromJson<String?>(json['layerId']),
      bottomId: serializer.fromJson<String>(json['bottomId']),
      footwearId: serializer.fromJson<String>(json['footwearId']),
      seed: serializer.fromJson<int>(json['seed']),
      status: serializer.fromJson<String>(json['status']),
      why: serializer.fromJson<String>(json['why']),
      thumbs: serializer.fromJson<int>(json['thumbs']),
      jobId: serializer.fromJson<String?>(json['jobId']),
      renderStatus: serializer.fromJson<String>(json['renderStatus']),
      renderNote: serializer.fromJson<String>(json['renderNote']),
      renderPath: serializer.fromJson<String?>(json['renderPath']),
      thumbPath: serializer.fromJson<String?>(json['thumbPath']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'date': serializer.toJson<String>(date),
      'genre': serializer.toJson<String>(genre),
      'topId': serializer.toJson<String>(topId),
      'layerId': serializer.toJson<String?>(layerId),
      'bottomId': serializer.toJson<String>(bottomId),
      'footwearId': serializer.toJson<String>(footwearId),
      'seed': serializer.toJson<int>(seed),
      'status': serializer.toJson<String>(status),
      'why': serializer.toJson<String>(why),
      'thumbs': serializer.toJson<int>(thumbs),
      'jobId': serializer.toJson<String?>(jobId),
      'renderStatus': serializer.toJson<String>(renderStatus),
      'renderNote': serializer.toJson<String>(renderNote),
      'renderPath': serializer.toJson<String?>(renderPath),
      'thumbPath': serializer.toJson<String?>(thumbPath),
    };
  }

  OutfitRow copyWith({
    int? id,
    String? date,
    String? genre,
    String? topId,
    Value<String?> layerId = const Value.absent(),
    String? bottomId,
    String? footwearId,
    int? seed,
    String? status,
    String? why,
    int? thumbs,
    Value<String?> jobId = const Value.absent(),
    String? renderStatus,
    String? renderNote,
    Value<String?> renderPath = const Value.absent(),
    Value<String?> thumbPath = const Value.absent(),
  }) => OutfitRow(
    id: id ?? this.id,
    date: date ?? this.date,
    genre: genre ?? this.genre,
    topId: topId ?? this.topId,
    layerId: layerId.present ? layerId.value : this.layerId,
    bottomId: bottomId ?? this.bottomId,
    footwearId: footwearId ?? this.footwearId,
    seed: seed ?? this.seed,
    status: status ?? this.status,
    why: why ?? this.why,
    thumbs: thumbs ?? this.thumbs,
    jobId: jobId.present ? jobId.value : this.jobId,
    renderStatus: renderStatus ?? this.renderStatus,
    renderNote: renderNote ?? this.renderNote,
    renderPath: renderPath.present ? renderPath.value : this.renderPath,
    thumbPath: thumbPath.present ? thumbPath.value : this.thumbPath,
  );
  OutfitRow copyWithCompanion(OutfitsCompanion data) {
    return OutfitRow(
      id: data.id.present ? data.id.value : this.id,
      date: data.date.present ? data.date.value : this.date,
      genre: data.genre.present ? data.genre.value : this.genre,
      topId: data.topId.present ? data.topId.value : this.topId,
      layerId: data.layerId.present ? data.layerId.value : this.layerId,
      bottomId: data.bottomId.present ? data.bottomId.value : this.bottomId,
      footwearId: data.footwearId.present
          ? data.footwearId.value
          : this.footwearId,
      seed: data.seed.present ? data.seed.value : this.seed,
      status: data.status.present ? data.status.value : this.status,
      why: data.why.present ? data.why.value : this.why,
      thumbs: data.thumbs.present ? data.thumbs.value : this.thumbs,
      jobId: data.jobId.present ? data.jobId.value : this.jobId,
      renderStatus: data.renderStatus.present
          ? data.renderStatus.value
          : this.renderStatus,
      renderNote: data.renderNote.present
          ? data.renderNote.value
          : this.renderNote,
      renderPath: data.renderPath.present
          ? data.renderPath.value
          : this.renderPath,
      thumbPath: data.thumbPath.present ? data.thumbPath.value : this.thumbPath,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OutfitRow(')
          ..write('id: $id, ')
          ..write('date: $date, ')
          ..write('genre: $genre, ')
          ..write('topId: $topId, ')
          ..write('layerId: $layerId, ')
          ..write('bottomId: $bottomId, ')
          ..write('footwearId: $footwearId, ')
          ..write('seed: $seed, ')
          ..write('status: $status, ')
          ..write('why: $why, ')
          ..write('thumbs: $thumbs, ')
          ..write('jobId: $jobId, ')
          ..write('renderStatus: $renderStatus, ')
          ..write('renderNote: $renderNote, ')
          ..write('renderPath: $renderPath, ')
          ..write('thumbPath: $thumbPath')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    date,
    genre,
    topId,
    layerId,
    bottomId,
    footwearId,
    seed,
    status,
    why,
    thumbs,
    jobId,
    renderStatus,
    renderNote,
    renderPath,
    thumbPath,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutfitRow &&
          other.id == this.id &&
          other.date == this.date &&
          other.genre == this.genre &&
          other.topId == this.topId &&
          other.layerId == this.layerId &&
          other.bottomId == this.bottomId &&
          other.footwearId == this.footwearId &&
          other.seed == this.seed &&
          other.status == this.status &&
          other.why == this.why &&
          other.thumbs == this.thumbs &&
          other.jobId == this.jobId &&
          other.renderStatus == this.renderStatus &&
          other.renderNote == this.renderNote &&
          other.renderPath == this.renderPath &&
          other.thumbPath == this.thumbPath);
}

class OutfitsCompanion extends UpdateCompanion<OutfitRow> {
  final Value<int> id;
  final Value<String> date;
  final Value<String> genre;
  final Value<String> topId;
  final Value<String?> layerId;
  final Value<String> bottomId;
  final Value<String> footwearId;
  final Value<int> seed;
  final Value<String> status;
  final Value<String> why;
  final Value<int> thumbs;
  final Value<String?> jobId;
  final Value<String> renderStatus;
  final Value<String> renderNote;
  final Value<String?> renderPath;
  final Value<String?> thumbPath;
  const OutfitsCompanion({
    this.id = const Value.absent(),
    this.date = const Value.absent(),
    this.genre = const Value.absent(),
    this.topId = const Value.absent(),
    this.layerId = const Value.absent(),
    this.bottomId = const Value.absent(),
    this.footwearId = const Value.absent(),
    this.seed = const Value.absent(),
    this.status = const Value.absent(),
    this.why = const Value.absent(),
    this.thumbs = const Value.absent(),
    this.jobId = const Value.absent(),
    this.renderStatus = const Value.absent(),
    this.renderNote = const Value.absent(),
    this.renderPath = const Value.absent(),
    this.thumbPath = const Value.absent(),
  });
  OutfitsCompanion.insert({
    this.id = const Value.absent(),
    required String date,
    required String genre,
    required String topId,
    this.layerId = const Value.absent(),
    required String bottomId,
    required String footwearId,
    required int seed,
    required String status,
    this.why = const Value.absent(),
    this.thumbs = const Value.absent(),
    this.jobId = const Value.absent(),
    this.renderStatus = const Value.absent(),
    this.renderNote = const Value.absent(),
    this.renderPath = const Value.absent(),
    this.thumbPath = const Value.absent(),
  }) : date = Value(date),
       genre = Value(genre),
       topId = Value(topId),
       bottomId = Value(bottomId),
       footwearId = Value(footwearId),
       seed = Value(seed),
       status = Value(status);
  static Insertable<OutfitRow> custom({
    Expression<int>? id,
    Expression<String>? date,
    Expression<String>? genre,
    Expression<String>? topId,
    Expression<String>? layerId,
    Expression<String>? bottomId,
    Expression<String>? footwearId,
    Expression<int>? seed,
    Expression<String>? status,
    Expression<String>? why,
    Expression<int>? thumbs,
    Expression<String>? jobId,
    Expression<String>? renderStatus,
    Expression<String>? renderNote,
    Expression<String>? renderPath,
    Expression<String>? thumbPath,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (date != null) 'date': date,
      if (genre != null) 'genre': genre,
      if (topId != null) 'top_id': topId,
      if (layerId != null) 'layer_id': layerId,
      if (bottomId != null) 'bottom_id': bottomId,
      if (footwearId != null) 'footwear_id': footwearId,
      if (seed != null) 'seed': seed,
      if (status != null) 'status': status,
      if (why != null) 'why': why,
      if (thumbs != null) 'thumbs': thumbs,
      if (jobId != null) 'job_id': jobId,
      if (renderStatus != null) 'render_status': renderStatus,
      if (renderNote != null) 'render_note': renderNote,
      if (renderPath != null) 'render_path': renderPath,
      if (thumbPath != null) 'thumb_path': thumbPath,
    });
  }

  OutfitsCompanion copyWith({
    Value<int>? id,
    Value<String>? date,
    Value<String>? genre,
    Value<String>? topId,
    Value<String?>? layerId,
    Value<String>? bottomId,
    Value<String>? footwearId,
    Value<int>? seed,
    Value<String>? status,
    Value<String>? why,
    Value<int>? thumbs,
    Value<String?>? jobId,
    Value<String>? renderStatus,
    Value<String>? renderNote,
    Value<String?>? renderPath,
    Value<String?>? thumbPath,
  }) {
    return OutfitsCompanion(
      id: id ?? this.id,
      date: date ?? this.date,
      genre: genre ?? this.genre,
      topId: topId ?? this.topId,
      layerId: layerId ?? this.layerId,
      bottomId: bottomId ?? this.bottomId,
      footwearId: footwearId ?? this.footwearId,
      seed: seed ?? this.seed,
      status: status ?? this.status,
      why: why ?? this.why,
      thumbs: thumbs ?? this.thumbs,
      jobId: jobId ?? this.jobId,
      renderStatus: renderStatus ?? this.renderStatus,
      renderNote: renderNote ?? this.renderNote,
      renderPath: renderPath ?? this.renderPath,
      thumbPath: thumbPath ?? this.thumbPath,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (genre.present) {
      map['genre'] = Variable<String>(genre.value);
    }
    if (topId.present) {
      map['top_id'] = Variable<String>(topId.value);
    }
    if (layerId.present) {
      map['layer_id'] = Variable<String>(layerId.value);
    }
    if (bottomId.present) {
      map['bottom_id'] = Variable<String>(bottomId.value);
    }
    if (footwearId.present) {
      map['footwear_id'] = Variable<String>(footwearId.value);
    }
    if (seed.present) {
      map['seed'] = Variable<int>(seed.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (why.present) {
      map['why'] = Variable<String>(why.value);
    }
    if (thumbs.present) {
      map['thumbs'] = Variable<int>(thumbs.value);
    }
    if (jobId.present) {
      map['job_id'] = Variable<String>(jobId.value);
    }
    if (renderStatus.present) {
      map['render_status'] = Variable<String>(renderStatus.value);
    }
    if (renderNote.present) {
      map['render_note'] = Variable<String>(renderNote.value);
    }
    if (renderPath.present) {
      map['render_path'] = Variable<String>(renderPath.value);
    }
    if (thumbPath.present) {
      map['thumb_path'] = Variable<String>(thumbPath.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutfitsCompanion(')
          ..write('id: $id, ')
          ..write('date: $date, ')
          ..write('genre: $genre, ')
          ..write('topId: $topId, ')
          ..write('layerId: $layerId, ')
          ..write('bottomId: $bottomId, ')
          ..write('footwearId: $footwearId, ')
          ..write('seed: $seed, ')
          ..write('status: $status, ')
          ..write('why: $why, ')
          ..write('thumbs: $thumbs, ')
          ..write('jobId: $jobId, ')
          ..write('renderStatus: $renderStatus, ')
          ..write('renderNote: $renderNote, ')
          ..write('renderPath: $renderPath, ')
          ..write('thumbPath: $thumbPath')
          ..write(')'))
        .toString();
  }
}

class $ReservedTable extends Reserved
    with TableInfo<$ReservedTable, ReservedRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReservedTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fromDateMeta = const VerificationMeta(
    'fromDate',
  );
  @override
  late final GeneratedColumn<String> fromDate = GeneratedColumn<String>(
    'from_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _topIdMeta = const VerificationMeta('topId');
  @override
  late final GeneratedColumn<String> topId = GeneratedColumn<String>(
    'top_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bottomIdMeta = const VerificationMeta(
    'bottomId',
  );
  @override
  late final GeneratedColumn<String> bottomId = GeneratedColumn<String>(
    'bottom_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _footwearIdMeta = const VerificationMeta(
    'footwearId',
  );
  @override
  late final GeneratedColumn<String> footwearId = GeneratedColumn<String>(
    'footwear_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    date,
    fromDate,
    topId,
    bottomId,
    footwearId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reserved';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReservedRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('from_date')) {
      context.handle(
        _fromDateMeta,
        fromDate.isAcceptableOrUnknown(data['from_date']!, _fromDateMeta),
      );
    } else if (isInserting) {
      context.missing(_fromDateMeta);
    }
    if (data.containsKey('top_id')) {
      context.handle(
        _topIdMeta,
        topId.isAcceptableOrUnknown(data['top_id']!, _topIdMeta),
      );
    } else if (isInserting) {
      context.missing(_topIdMeta);
    }
    if (data.containsKey('bottom_id')) {
      context.handle(
        _bottomIdMeta,
        bottomId.isAcceptableOrUnknown(data['bottom_id']!, _bottomIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bottomIdMeta);
    }
    if (data.containsKey('footwear_id')) {
      context.handle(
        _footwearIdMeta,
        footwearId.isAcceptableOrUnknown(data['footwear_id']!, _footwearIdMeta),
      );
    } else if (isInserting) {
      context.missing(_footwearIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {date};
  @override
  ReservedRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReservedRow(
      date: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date'],
      )!,
      fromDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}from_date'],
      )!,
      topId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}top_id'],
      )!,
      bottomId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bottom_id'],
      )!,
      footwearId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}footwear_id'],
      )!,
    );
  }

  @override
  $ReservedTable createAlias(String alias) {
    return $ReservedTable(attachedDatabase, alias);
  }
}

class ReservedRow extends DataClass implements Insertable<ReservedRow> {
  final String date;
  final String fromDate;
  final String topId;
  final String bottomId;
  final String footwearId;
  const ReservedRow({
    required this.date,
    required this.fromDate,
    required this.topId,
    required this.bottomId,
    required this.footwearId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['date'] = Variable<String>(date);
    map['from_date'] = Variable<String>(fromDate);
    map['top_id'] = Variable<String>(topId);
    map['bottom_id'] = Variable<String>(bottomId);
    map['footwear_id'] = Variable<String>(footwearId);
    return map;
  }

  ReservedCompanion toCompanion(bool nullToAbsent) {
    return ReservedCompanion(
      date: Value(date),
      fromDate: Value(fromDate),
      topId: Value(topId),
      bottomId: Value(bottomId),
      footwearId: Value(footwearId),
    );
  }

  factory ReservedRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReservedRow(
      date: serializer.fromJson<String>(json['date']),
      fromDate: serializer.fromJson<String>(json['fromDate']),
      topId: serializer.fromJson<String>(json['topId']),
      bottomId: serializer.fromJson<String>(json['bottomId']),
      footwearId: serializer.fromJson<String>(json['footwearId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'date': serializer.toJson<String>(date),
      'fromDate': serializer.toJson<String>(fromDate),
      'topId': serializer.toJson<String>(topId),
      'bottomId': serializer.toJson<String>(bottomId),
      'footwearId': serializer.toJson<String>(footwearId),
    };
  }

  ReservedRow copyWith({
    String? date,
    String? fromDate,
    String? topId,
    String? bottomId,
    String? footwearId,
  }) => ReservedRow(
    date: date ?? this.date,
    fromDate: fromDate ?? this.fromDate,
    topId: topId ?? this.topId,
    bottomId: bottomId ?? this.bottomId,
    footwearId: footwearId ?? this.footwearId,
  );
  ReservedRow copyWithCompanion(ReservedCompanion data) {
    return ReservedRow(
      date: data.date.present ? data.date.value : this.date,
      fromDate: data.fromDate.present ? data.fromDate.value : this.fromDate,
      topId: data.topId.present ? data.topId.value : this.topId,
      bottomId: data.bottomId.present ? data.bottomId.value : this.bottomId,
      footwearId: data.footwearId.present
          ? data.footwearId.value
          : this.footwearId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReservedRow(')
          ..write('date: $date, ')
          ..write('fromDate: $fromDate, ')
          ..write('topId: $topId, ')
          ..write('bottomId: $bottomId, ')
          ..write('footwearId: $footwearId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(date, fromDate, topId, bottomId, footwearId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReservedRow &&
          other.date == this.date &&
          other.fromDate == this.fromDate &&
          other.topId == this.topId &&
          other.bottomId == this.bottomId &&
          other.footwearId == this.footwearId);
}

class ReservedCompanion extends UpdateCompanion<ReservedRow> {
  final Value<String> date;
  final Value<String> fromDate;
  final Value<String> topId;
  final Value<String> bottomId;
  final Value<String> footwearId;
  final Value<int> rowid;
  const ReservedCompanion({
    this.date = const Value.absent(),
    this.fromDate = const Value.absent(),
    this.topId = const Value.absent(),
    this.bottomId = const Value.absent(),
    this.footwearId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReservedCompanion.insert({
    required String date,
    required String fromDate,
    required String topId,
    required String bottomId,
    required String footwearId,
    this.rowid = const Value.absent(),
  }) : date = Value(date),
       fromDate = Value(fromDate),
       topId = Value(topId),
       bottomId = Value(bottomId),
       footwearId = Value(footwearId);
  static Insertable<ReservedRow> custom({
    Expression<String>? date,
    Expression<String>? fromDate,
    Expression<String>? topId,
    Expression<String>? bottomId,
    Expression<String>? footwearId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (date != null) 'date': date,
      if (fromDate != null) 'from_date': fromDate,
      if (topId != null) 'top_id': topId,
      if (bottomId != null) 'bottom_id': bottomId,
      if (footwearId != null) 'footwear_id': footwearId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReservedCompanion copyWith({
    Value<String>? date,
    Value<String>? fromDate,
    Value<String>? topId,
    Value<String>? bottomId,
    Value<String>? footwearId,
    Value<int>? rowid,
  }) {
    return ReservedCompanion(
      date: date ?? this.date,
      fromDate: fromDate ?? this.fromDate,
      topId: topId ?? this.topId,
      bottomId: bottomId ?? this.bottomId,
      footwearId: footwearId ?? this.footwearId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (fromDate.present) {
      map['from_date'] = Variable<String>(fromDate.value);
    }
    if (topId.present) {
      map['top_id'] = Variable<String>(topId.value);
    }
    if (bottomId.present) {
      map['bottom_id'] = Variable<String>(bottomId.value);
    }
    if (footwearId.present) {
      map['footwear_id'] = Variable<String>(footwearId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReservedCompanion(')
          ..write('date: $date, ')
          ..write('fromDate: $fromDate, ')
          ..write('topId: $topId, ')
          ..write('bottomId: $bottomId, ')
          ..write('footwearId: $footwearId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $IroningTasksTable extends IroningTasks
    with TableInfo<$IroningTasksTable, IroningRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $IroningTasksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _outfitDateMeta = const VerificationMeta(
    'outfitDate',
  );
  @override
  late final GeneratedColumn<String> outfitDate = GeneratedColumn<String>(
    'outfit_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _itemIdsMeta = const VerificationMeta(
    'itemIds',
  );
  @override
  late final GeneratedColumn<String> itemIds = GeneratedColumn<String>(
    'item_ids',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _messageMeta = const VerificationMeta(
    'message',
  );
  @override
  late final GeneratedColumn<String> message = GeneratedColumn<String>(
    'message',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _doneMeta = const VerificationMeta('done');
  @override
  late final GeneratedColumn<bool> done = GeneratedColumn<bool>(
    'done',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("done" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _expiresAtMeta = const VerificationMeta(
    'expiresAt',
  );
  @override
  late final GeneratedColumn<DateTime> expiresAt = GeneratedColumn<DateTime>(
    'expires_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    outfitDate,
    itemIds,
    message,
    done,
    expiresAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ironing_tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<IroningRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('outfit_date')) {
      context.handle(
        _outfitDateMeta,
        outfitDate.isAcceptableOrUnknown(data['outfit_date']!, _outfitDateMeta),
      );
    } else if (isInserting) {
      context.missing(_outfitDateMeta);
    }
    if (data.containsKey('item_ids')) {
      context.handle(
        _itemIdsMeta,
        itemIds.isAcceptableOrUnknown(data['item_ids']!, _itemIdsMeta),
      );
    } else if (isInserting) {
      context.missing(_itemIdsMeta);
    }
    if (data.containsKey('message')) {
      context.handle(
        _messageMeta,
        message.isAcceptableOrUnknown(data['message']!, _messageMeta),
      );
    } else if (isInserting) {
      context.missing(_messageMeta);
    }
    if (data.containsKey('done')) {
      context.handle(
        _doneMeta,
        done.isAcceptableOrUnknown(data['done']!, _doneMeta),
      );
    }
    if (data.containsKey('expires_at')) {
      context.handle(
        _expiresAtMeta,
        expiresAt.isAcceptableOrUnknown(data['expires_at']!, _expiresAtMeta),
      );
    } else if (isInserting) {
      context.missing(_expiresAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {outfitDate};
  @override
  IroningRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return IroningRow(
      outfitDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}outfit_date'],
      )!,
      itemIds: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}item_ids'],
      )!,
      message: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message'],
      )!,
      done: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}done'],
      )!,
      expiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}expires_at'],
      )!,
    );
  }

  @override
  $IroningTasksTable createAlias(String alias) {
    return $IroningTasksTable(attachedDatabase, alias);
  }
}

class IroningRow extends DataClass implements Insertable<IroningRow> {
  final String outfitDate;
  final String itemIds;
  final String message;
  final bool done;
  final DateTime expiresAt;
  const IroningRow({
    required this.outfitDate,
    required this.itemIds,
    required this.message,
    required this.done,
    required this.expiresAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['outfit_date'] = Variable<String>(outfitDate);
    map['item_ids'] = Variable<String>(itemIds);
    map['message'] = Variable<String>(message);
    map['done'] = Variable<bool>(done);
    map['expires_at'] = Variable<DateTime>(expiresAt);
    return map;
  }

  IroningTasksCompanion toCompanion(bool nullToAbsent) {
    return IroningTasksCompanion(
      outfitDate: Value(outfitDate),
      itemIds: Value(itemIds),
      message: Value(message),
      done: Value(done),
      expiresAt: Value(expiresAt),
    );
  }

  factory IroningRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return IroningRow(
      outfitDate: serializer.fromJson<String>(json['outfitDate']),
      itemIds: serializer.fromJson<String>(json['itemIds']),
      message: serializer.fromJson<String>(json['message']),
      done: serializer.fromJson<bool>(json['done']),
      expiresAt: serializer.fromJson<DateTime>(json['expiresAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'outfitDate': serializer.toJson<String>(outfitDate),
      'itemIds': serializer.toJson<String>(itemIds),
      'message': serializer.toJson<String>(message),
      'done': serializer.toJson<bool>(done),
      'expiresAt': serializer.toJson<DateTime>(expiresAt),
    };
  }

  IroningRow copyWith({
    String? outfitDate,
    String? itemIds,
    String? message,
    bool? done,
    DateTime? expiresAt,
  }) => IroningRow(
    outfitDate: outfitDate ?? this.outfitDate,
    itemIds: itemIds ?? this.itemIds,
    message: message ?? this.message,
    done: done ?? this.done,
    expiresAt: expiresAt ?? this.expiresAt,
  );
  IroningRow copyWithCompanion(IroningTasksCompanion data) {
    return IroningRow(
      outfitDate: data.outfitDate.present
          ? data.outfitDate.value
          : this.outfitDate,
      itemIds: data.itemIds.present ? data.itemIds.value : this.itemIds,
      message: data.message.present ? data.message.value : this.message,
      done: data.done.present ? data.done.value : this.done,
      expiresAt: data.expiresAt.present ? data.expiresAt.value : this.expiresAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('IroningRow(')
          ..write('outfitDate: $outfitDate, ')
          ..write('itemIds: $itemIds, ')
          ..write('message: $message, ')
          ..write('done: $done, ')
          ..write('expiresAt: $expiresAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(outfitDate, itemIds, message, done, expiresAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is IroningRow &&
          other.outfitDate == this.outfitDate &&
          other.itemIds == this.itemIds &&
          other.message == this.message &&
          other.done == this.done &&
          other.expiresAt == this.expiresAt);
}

class IroningTasksCompanion extends UpdateCompanion<IroningRow> {
  final Value<String> outfitDate;
  final Value<String> itemIds;
  final Value<String> message;
  final Value<bool> done;
  final Value<DateTime> expiresAt;
  final Value<int> rowid;
  const IroningTasksCompanion({
    this.outfitDate = const Value.absent(),
    this.itemIds = const Value.absent(),
    this.message = const Value.absent(),
    this.done = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  IroningTasksCompanion.insert({
    required String outfitDate,
    required String itemIds,
    required String message,
    this.done = const Value.absent(),
    required DateTime expiresAt,
    this.rowid = const Value.absent(),
  }) : outfitDate = Value(outfitDate),
       itemIds = Value(itemIds),
       message = Value(message),
       expiresAt = Value(expiresAt);
  static Insertable<IroningRow> custom({
    Expression<String>? outfitDate,
    Expression<String>? itemIds,
    Expression<String>? message,
    Expression<bool>? done,
    Expression<DateTime>? expiresAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (outfitDate != null) 'outfit_date': outfitDate,
      if (itemIds != null) 'item_ids': itemIds,
      if (message != null) 'message': message,
      if (done != null) 'done': done,
      if (expiresAt != null) 'expires_at': expiresAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  IroningTasksCompanion copyWith({
    Value<String>? outfitDate,
    Value<String>? itemIds,
    Value<String>? message,
    Value<bool>? done,
    Value<DateTime>? expiresAt,
    Value<int>? rowid,
  }) {
    return IroningTasksCompanion(
      outfitDate: outfitDate ?? this.outfitDate,
      itemIds: itemIds ?? this.itemIds,
      message: message ?? this.message,
      done: done ?? this.done,
      expiresAt: expiresAt ?? this.expiresAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (outfitDate.present) {
      map['outfit_date'] = Variable<String>(outfitDate.value);
    }
    if (itemIds.present) {
      map['item_ids'] = Variable<String>(itemIds.value);
    }
    if (message.present) {
      map['message'] = Variable<String>(message.value);
    }
    if (done.present) {
      map['done'] = Variable<bool>(done.value);
    }
    if (expiresAt.present) {
      map['expires_at'] = Variable<DateTime>(expiresAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('IroningTasksCompanion(')
          ..write('outfitDate: $outfitDate, ')
          ..write('itemIds: $itemIds, ')
          ..write('message: $message, ')
          ..write('done: $done, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PairRatingsTable extends PairRatings
    with TableInfo<$PairRatingsTable, PairRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PairRatingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _topIdMeta = const VerificationMeta('topId');
  @override
  late final GeneratedColumn<String> topId = GeneratedColumn<String>(
    'top_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bottomIdMeta = const VerificationMeta(
    'bottomId',
  );
  @override
  late final GeneratedColumn<String> bottomId = GeneratedColumn<String>(
    'bottom_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ratingMeta = const VerificationMeta('rating');
  @override
  late final GeneratedColumn<int> rating = GeneratedColumn<int>(
    'rating',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [topId, bottomId, rating];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pair_ratings';
  @override
  VerificationContext validateIntegrity(
    Insertable<PairRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('top_id')) {
      context.handle(
        _topIdMeta,
        topId.isAcceptableOrUnknown(data['top_id']!, _topIdMeta),
      );
    } else if (isInserting) {
      context.missing(_topIdMeta);
    }
    if (data.containsKey('bottom_id')) {
      context.handle(
        _bottomIdMeta,
        bottomId.isAcceptableOrUnknown(data['bottom_id']!, _bottomIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bottomIdMeta);
    }
    if (data.containsKey('rating')) {
      context.handle(
        _ratingMeta,
        rating.isAcceptableOrUnknown(data['rating']!, _ratingMeta),
      );
    } else if (isInserting) {
      context.missing(_ratingMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {topId, bottomId};
  @override
  PairRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PairRow(
      topId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}top_id'],
      )!,
      bottomId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bottom_id'],
      )!,
      rating: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rating'],
      )!,
    );
  }

  @override
  $PairRatingsTable createAlias(String alias) {
    return $PairRatingsTable(attachedDatabase, alias);
  }
}

class PairRow extends DataClass implements Insertable<PairRow> {
  final String topId;
  final String bottomId;
  final int rating;
  const PairRow({
    required this.topId,
    required this.bottomId,
    required this.rating,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['top_id'] = Variable<String>(topId);
    map['bottom_id'] = Variable<String>(bottomId);
    map['rating'] = Variable<int>(rating);
    return map;
  }

  PairRatingsCompanion toCompanion(bool nullToAbsent) {
    return PairRatingsCompanion(
      topId: Value(topId),
      bottomId: Value(bottomId),
      rating: Value(rating),
    );
  }

  factory PairRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PairRow(
      topId: serializer.fromJson<String>(json['topId']),
      bottomId: serializer.fromJson<String>(json['bottomId']),
      rating: serializer.fromJson<int>(json['rating']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'topId': serializer.toJson<String>(topId),
      'bottomId': serializer.toJson<String>(bottomId),
      'rating': serializer.toJson<int>(rating),
    };
  }

  PairRow copyWith({String? topId, String? bottomId, int? rating}) => PairRow(
    topId: topId ?? this.topId,
    bottomId: bottomId ?? this.bottomId,
    rating: rating ?? this.rating,
  );
  PairRow copyWithCompanion(PairRatingsCompanion data) {
    return PairRow(
      topId: data.topId.present ? data.topId.value : this.topId,
      bottomId: data.bottomId.present ? data.bottomId.value : this.bottomId,
      rating: data.rating.present ? data.rating.value : this.rating,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PairRow(')
          ..write('topId: $topId, ')
          ..write('bottomId: $bottomId, ')
          ..write('rating: $rating')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(topId, bottomId, rating);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PairRow &&
          other.topId == this.topId &&
          other.bottomId == this.bottomId &&
          other.rating == this.rating);
}

class PairRatingsCompanion extends UpdateCompanion<PairRow> {
  final Value<String> topId;
  final Value<String> bottomId;
  final Value<int> rating;
  final Value<int> rowid;
  const PairRatingsCompanion({
    this.topId = const Value.absent(),
    this.bottomId = const Value.absent(),
    this.rating = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PairRatingsCompanion.insert({
    required String topId,
    required String bottomId,
    required int rating,
    this.rowid = const Value.absent(),
  }) : topId = Value(topId),
       bottomId = Value(bottomId),
       rating = Value(rating);
  static Insertable<PairRow> custom({
    Expression<String>? topId,
    Expression<String>? bottomId,
    Expression<int>? rating,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (topId != null) 'top_id': topId,
      if (bottomId != null) 'bottom_id': bottomId,
      if (rating != null) 'rating': rating,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PairRatingsCompanion copyWith({
    Value<String>? topId,
    Value<String>? bottomId,
    Value<int>? rating,
    Value<int>? rowid,
  }) {
    return PairRatingsCompanion(
      topId: topId ?? this.topId,
      bottomId: bottomId ?? this.bottomId,
      rating: rating ?? this.rating,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (topId.present) {
      map['top_id'] = Variable<String>(topId.value);
    }
    if (bottomId.present) {
      map['bottom_id'] = Variable<String>(bottomId.value);
    }
    if (rating.present) {
      map['rating'] = Variable<int>(rating.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PairRatingsCompanion(')
          ..write('topId: $topId, ')
          ..write('bottomId: $bottomId, ')
          ..write('rating: $rating, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $KvTable extends Kv with TableInfo<$KvTable, KvRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $KvTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'kv';
  @override
  VerificationContext validateIntegrity(
    Insertable<KvRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  KvRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return KvRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $KvTable createAlias(String alias) {
    return $KvTable(attachedDatabase, alias);
  }
}

class KvRow extends DataClass implements Insertable<KvRow> {
  final String key;
  final String value;
  const KvRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  KvCompanion toCompanion(bool nullToAbsent) {
    return KvCompanion(key: Value(key), value: Value(value));
  }

  factory KvRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return KvRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  KvRow copyWith({String? key, String? value}) =>
      KvRow(key: key ?? this.key, value: value ?? this.value);
  KvRow copyWithCompanion(KvCompanion data) {
    return KvRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('KvRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is KvRow && other.key == this.key && other.value == this.value);
}

class KvCompanion extends UpdateCompanion<KvRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const KvCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  KvCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<KvRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  KvCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return KvCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('KvCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDb extends GeneratedDatabase {
  _$AppDb(QueryExecutor e) : super(e);
  $AppDbManager get managers => $AppDbManager(this);
  late final $CategoriesTable categories = $CategoriesTable(this);
  late final $ItemsTable items = $ItemsTable(this);
  late final $WeekPlansTable weekPlans = $WeekPlansTable(this);
  late final $OutfitsTable outfits = $OutfitsTable(this);
  late final $ReservedTable reserved = $ReservedTable(this);
  late final $IroningTasksTable ironingTasks = $IroningTasksTable(this);
  late final $PairRatingsTable pairRatings = $PairRatingsTable(this);
  late final $KvTable kv = $KvTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    categories,
    items,
    weekPlans,
    outfits,
    reserved,
    ironingTasks,
    pairRatings,
    kv,
  ];
}

typedef $$CategoriesTableCreateCompanionBuilder = CategoriesCompanion Function({
  required String id,
  required String json,
  Value<int> rowid,
});
typedef $$CategoriesTableUpdateCompanionBuilder = CategoriesCompanion Function({
  Value<String> id,
  Value<String> json,
  Value<int> rowid,
});

class $$CategoriesTableFilterComposer
    extends Composer<_$AppDb, $CategoriesTable> {
  $$CategoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get json => $composableBuilder(
    column: $table.json,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CategoriesTableOrderingComposer
    extends Composer<_$AppDb, $CategoriesTable> {
  $$CategoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get json => $composableBuilder(
    column: $table.json,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CategoriesTableAnnotationComposer
    extends Composer<_$AppDb, $CategoriesTable> {
  $$CategoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get json =>
      $composableBuilder(column: $table.json, builder: (column) => column);
}

class $$CategoriesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $CategoriesTable,
          CategoryRow,
          $$CategoriesTableFilterComposer,
          $$CategoriesTableOrderingComposer,
          $$CategoriesTableAnnotationComposer,
          $$CategoriesTableCreateCompanionBuilder,
          $$CategoriesTableUpdateCompanionBuilder,
          (CategoryRow, BaseReferences<_$AppDb, $CategoriesTable, CategoryRow>),
          CategoryRow,
          PrefetchHooks Function()
        > {
  $$CategoriesTableTableManager(_$AppDb db, $CategoriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CategoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CategoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CategoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> json = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => CategoriesCompanion(id: id, json: json, rowid: rowid),
          createCompanionCallback: ({
            required String id,
            required String json,
            Value<int> rowid = const Value.absent(),
          }) => CategoriesCompanion.insert(id: id, json: json, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CategoriesTable, CategoryRow>(table),
                  BaseReferences<_$AppDb, $CategoriesTable, CategoryRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CategoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $CategoriesTable,
      CategoryRow,
      $$CategoriesTableFilterComposer,
      $$CategoriesTableOrderingComposer,
      $$CategoriesTableAnnotationComposer,
      $$CategoriesTableCreateCompanionBuilder,
      $$CategoriesTableUpdateCompanionBuilder,
      (CategoryRow, BaseReferences<_$AppDb, $CategoriesTable, CategoryRow>),
      CategoryRow,
      PrefetchHooks Function()
    >;
typedef $$ItemsTableCreateCompanionBuilder = ItemsCompanion Function({
  required String id,
  required String categoryId,
  required String name,
  required String photoPath,
  Value<String?> cutoutPath,
  Value<double> labL,
  Value<double> labA,
  Value<double> labB,
  required String tone,
  Value<bool> toneOverridden,
  Value<String?> typeGuess,
  Value<String> description,
  Value<bool> canLayer,
  Value<bool> needsIroning,
  Value<bool> active,
  Value<bool> removed,
  Value<Upload> upload,
  Value<String> fit,
  Value<int> rowid,
});
typedef $$ItemsTableUpdateCompanionBuilder = ItemsCompanion Function({
  Value<String> id,
  Value<String> categoryId,
  Value<String> name,
  Value<String> photoPath,
  Value<String?> cutoutPath,
  Value<double> labL,
  Value<double> labA,
  Value<double> labB,
  Value<String> tone,
  Value<bool> toneOverridden,
  Value<String?> typeGuess,
  Value<String> description,
  Value<bool> canLayer,
  Value<bool> needsIroning,
  Value<bool> active,
  Value<bool> removed,
  Value<Upload> upload,
  Value<String> fit,
  Value<int> rowid,
});

class $$ItemsTableFilterComposer extends Composer<_$AppDb, $ItemsTable> {
  $$ItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cutoutPath => $composableBuilder(
    column: $table.cutoutPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get labL => $composableBuilder(
    column: $table.labL,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get labA => $composableBuilder(
    column: $table.labA,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get labB => $composableBuilder(
    column: $table.labB,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tone => $composableBuilder(
    column: $table.tone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get toneOverridden => $composableBuilder(
    column: $table.toneOverridden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get typeGuess => $composableBuilder(
    column: $table.typeGuess,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get canLayer => $composableBuilder(
    column: $table.canLayer,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get needsIroning => $composableBuilder(
    column: $table.needsIroning,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get removed => $composableBuilder(
    column: $table.removed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<Upload, Upload, int> get upload =>
      $composableBuilder(
        column: $table.upload,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get fit => $composableBuilder(
    column: $table.fit,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ItemsTableOrderingComposer extends Composer<_$AppDb, $ItemsTable> {
  $$ItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cutoutPath => $composableBuilder(
    column: $table.cutoutPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get labL => $composableBuilder(
    column: $table.labL,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get labA => $composableBuilder(
    column: $table.labA,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get labB => $composableBuilder(
    column: $table.labB,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tone => $composableBuilder(
    column: $table.tone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get toneOverridden => $composableBuilder(
    column: $table.toneOverridden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get typeGuess => $composableBuilder(
    column: $table.typeGuess,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get canLayer => $composableBuilder(
    column: $table.canLayer,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get needsIroning => $composableBuilder(
    column: $table.needsIroning,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get removed => $composableBuilder(
    column: $table.removed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get upload => $composableBuilder(
    column: $table.upload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fit => $composableBuilder(
    column: $table.fit,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ItemsTableAnnotationComposer extends Composer<_$AppDb, $ItemsTable> {
  $$ItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get photoPath =>
      $composableBuilder(column: $table.photoPath, builder: (column) => column);

  GeneratedColumn<String> get cutoutPath => $composableBuilder(
    column: $table.cutoutPath,
    builder: (column) => column,
  );

  GeneratedColumn<double> get labL =>
      $composableBuilder(column: $table.labL, builder: (column) => column);

  GeneratedColumn<double> get labA =>
      $composableBuilder(column: $table.labA, builder: (column) => column);

  GeneratedColumn<double> get labB =>
      $composableBuilder(column: $table.labB, builder: (column) => column);

  GeneratedColumn<String> get tone =>
      $composableBuilder(column: $table.tone, builder: (column) => column);

  GeneratedColumn<bool> get toneOverridden => $composableBuilder(
    column: $table.toneOverridden,
    builder: (column) => column,
  );

  GeneratedColumn<String> get typeGuess =>
      $composableBuilder(column: $table.typeGuess, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get canLayer =>
      $composableBuilder(column: $table.canLayer, builder: (column) => column);

  GeneratedColumn<bool> get needsIroning => $composableBuilder(
    column: $table.needsIroning,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  GeneratedColumn<bool> get removed =>
      $composableBuilder(column: $table.removed, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Upload, int> get upload =>
      $composableBuilder(column: $table.upload, builder: (column) => column);

  GeneratedColumn<String> get fit =>
      $composableBuilder(column: $table.fit, builder: (column) => column);
}

class $$ItemsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ItemsTable,
          ItemRow,
          $$ItemsTableFilterComposer,
          $$ItemsTableOrderingComposer,
          $$ItemsTableAnnotationComposer,
          $$ItemsTableCreateCompanionBuilder,
          $$ItemsTableUpdateCompanionBuilder,
          (ItemRow, BaseReferences<_$AppDb, $ItemsTable, ItemRow>),
          ItemRow,
          PrefetchHooks Function()
        > {
  $$ItemsTableTableManager(_$AppDb db, $ItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> categoryId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> photoPath = const Value.absent(),
                Value<String?> cutoutPath = const Value.absent(),
                Value<double> labL = const Value.absent(),
                Value<double> labA = const Value.absent(),
                Value<double> labB = const Value.absent(),
                Value<String> tone = const Value.absent(),
                Value<bool> toneOverridden = const Value.absent(),
                Value<String?> typeGuess = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<bool> canLayer = const Value.absent(),
                Value<bool> needsIroning = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<bool> removed = const Value.absent(),
                Value<Upload> upload = const Value.absent(),
                Value<String> fit = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ItemsCompanion(
                id: id,
                categoryId: categoryId,
                name: name,
                photoPath: photoPath,
                cutoutPath: cutoutPath,
                labL: labL,
                labA: labA,
                labB: labB,
                tone: tone,
                toneOverridden: toneOverridden,
                typeGuess: typeGuess,
                description: description,
                canLayer: canLayer,
                needsIroning: needsIroning,
                active: active,
                removed: removed,
                upload: upload,
                fit: fit,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String categoryId,
                required String name,
                required String photoPath,
                Value<String?> cutoutPath = const Value.absent(),
                Value<double> labL = const Value.absent(),
                Value<double> labA = const Value.absent(),
                Value<double> labB = const Value.absent(),
                required String tone,
                Value<bool> toneOverridden = const Value.absent(),
                Value<String?> typeGuess = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<bool> canLayer = const Value.absent(),
                Value<bool> needsIroning = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<bool> removed = const Value.absent(),
                Value<Upload> upload = const Value.absent(),
                Value<String> fit = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ItemsCompanion.insert(
                id: id,
                categoryId: categoryId,
                name: name,
                photoPath: photoPath,
                cutoutPath: cutoutPath,
                labL: labL,
                labA: labA,
                labB: labB,
                tone: tone,
                toneOverridden: toneOverridden,
                typeGuess: typeGuess,
                description: description,
                canLayer: canLayer,
                needsIroning: needsIroning,
                active: active,
                removed: removed,
                upload: upload,
                fit: fit,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ItemsTable, ItemRow>(table),
                  BaseReferences<_$AppDb, $ItemsTable, ItemRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ItemsTable,
      ItemRow,
      $$ItemsTableFilterComposer,
      $$ItemsTableOrderingComposer,
      $$ItemsTableAnnotationComposer,
      $$ItemsTableCreateCompanionBuilder,
      $$ItemsTableUpdateCompanionBuilder,
      (ItemRow, BaseReferences<_$AppDb, $ItemsTable, ItemRow>),
      ItemRow,
      PrefetchHooks Function()
    >;
typedef $$WeekPlansTableCreateCompanionBuilder = WeekPlansCompanion Function({
  required String weekStart,
  required String startGenre,
  required DateTime createdAt,
  Value<int> rowid,
});
typedef $$WeekPlansTableUpdateCompanionBuilder = WeekPlansCompanion Function({
  Value<String> weekStart,
  Value<String> startGenre,
  Value<DateTime> createdAt,
  Value<int> rowid,
});

class $$WeekPlansTableFilterComposer
    extends Composer<_$AppDb, $WeekPlansTable> {
  $$WeekPlansTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get weekStart => $composableBuilder(
    column: $table.weekStart,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startGenre => $composableBuilder(
    column: $table.startGenre,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$WeekPlansTableOrderingComposer
    extends Composer<_$AppDb, $WeekPlansTable> {
  $$WeekPlansTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get weekStart => $composableBuilder(
    column: $table.weekStart,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startGenre => $composableBuilder(
    column: $table.startGenre,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WeekPlansTableAnnotationComposer
    extends Composer<_$AppDb, $WeekPlansTable> {
  $$WeekPlansTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get weekStart =>
      $composableBuilder(column: $table.weekStart, builder: (column) => column);

  GeneratedColumn<String> get startGenre => $composableBuilder(
    column: $table.startGenre,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$WeekPlansTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $WeekPlansTable,
          WeekRow,
          $$WeekPlansTableFilterComposer,
          $$WeekPlansTableOrderingComposer,
          $$WeekPlansTableAnnotationComposer,
          $$WeekPlansTableCreateCompanionBuilder,
          $$WeekPlansTableUpdateCompanionBuilder,
          (WeekRow, BaseReferences<_$AppDb, $WeekPlansTable, WeekRow>),
          WeekRow,
          PrefetchHooks Function()
        > {
  $$WeekPlansTableTableManager(_$AppDb db, $WeekPlansTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WeekPlansTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WeekPlansTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WeekPlansTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> weekStart = const Value.absent(),
                Value<String> startGenre = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WeekPlansCompanion(
                weekStart: weekStart,
                startGenre: startGenre,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String weekStart,
                required String startGenre,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => WeekPlansCompanion.insert(
                weekStart: weekStart,
                startGenre: startGenre,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WeekPlansTable, WeekRow>(table),
                  BaseReferences<_$AppDb, $WeekPlansTable, WeekRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$WeekPlansTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $WeekPlansTable,
      WeekRow,
      $$WeekPlansTableFilterComposer,
      $$WeekPlansTableOrderingComposer,
      $$WeekPlansTableAnnotationComposer,
      $$WeekPlansTableCreateCompanionBuilder,
      $$WeekPlansTableUpdateCompanionBuilder,
      (WeekRow, BaseReferences<_$AppDb, $WeekPlansTable, WeekRow>),
      WeekRow,
      PrefetchHooks Function()
    >;
typedef $$OutfitsTableCreateCompanionBuilder = OutfitsCompanion Function({
  Value<int> id,
  required String date,
  required String genre,
  required String topId,
  Value<String?> layerId,
  required String bottomId,
  required String footwearId,
  required int seed,
  required String status,
  Value<String> why,
  Value<int> thumbs,
  Value<String?> jobId,
  Value<String> renderStatus,
  Value<String> renderNote,
  Value<String?> renderPath,
  Value<String?> thumbPath,
});
typedef $$OutfitsTableUpdateCompanionBuilder = OutfitsCompanion Function({
  Value<int> id,
  Value<String> date,
  Value<String> genre,
  Value<String> topId,
  Value<String?> layerId,
  Value<String> bottomId,
  Value<String> footwearId,
  Value<int> seed,
  Value<String> status,
  Value<String> why,
  Value<int> thumbs,
  Value<String?> jobId,
  Value<String> renderStatus,
  Value<String> renderNote,
  Value<String?> renderPath,
  Value<String?> thumbPath,
});

class $$OutfitsTableFilterComposer extends Composer<_$AppDb, $OutfitsTable> {
  $$OutfitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get genre => $composableBuilder(
    column: $table.genre,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get topId => $composableBuilder(
    column: $table.topId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get layerId => $composableBuilder(
    column: $table.layerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bottomId => $composableBuilder(
    column: $table.bottomId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get footwearId => $composableBuilder(
    column: $table.footwearId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seed => $composableBuilder(
    column: $table.seed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get why => $composableBuilder(
    column: $table.why,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get thumbs => $composableBuilder(
    column: $table.thumbs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get jobId => $composableBuilder(
    column: $table.jobId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get renderStatus => $composableBuilder(
    column: $table.renderStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get renderNote => $composableBuilder(
    column: $table.renderNote,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get renderPath => $composableBuilder(
    column: $table.renderPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbPath => $composableBuilder(
    column: $table.thumbPath,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OutfitsTableOrderingComposer extends Composer<_$AppDb, $OutfitsTable> {
  $$OutfitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get genre => $composableBuilder(
    column: $table.genre,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get topId => $composableBuilder(
    column: $table.topId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get layerId => $composableBuilder(
    column: $table.layerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bottomId => $composableBuilder(
    column: $table.bottomId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get footwearId => $composableBuilder(
    column: $table.footwearId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seed => $composableBuilder(
    column: $table.seed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get why => $composableBuilder(
    column: $table.why,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get thumbs => $composableBuilder(
    column: $table.thumbs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get jobId => $composableBuilder(
    column: $table.jobId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get renderStatus => $composableBuilder(
    column: $table.renderStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get renderNote => $composableBuilder(
    column: $table.renderNote,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get renderPath => $composableBuilder(
    column: $table.renderPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbPath => $composableBuilder(
    column: $table.thumbPath,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OutfitsTableAnnotationComposer
    extends Composer<_$AppDb, $OutfitsTable> {
  $$OutfitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<String> get genre =>
      $composableBuilder(column: $table.genre, builder: (column) => column);

  GeneratedColumn<String> get topId =>
      $composableBuilder(column: $table.topId, builder: (column) => column);

  GeneratedColumn<String> get layerId =>
      $composableBuilder(column: $table.layerId, builder: (column) => column);

  GeneratedColumn<String> get bottomId =>
      $composableBuilder(column: $table.bottomId, builder: (column) => column);

  GeneratedColumn<String> get footwearId => $composableBuilder(
    column: $table.footwearId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get seed =>
      $composableBuilder(column: $table.seed, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get why =>
      $composableBuilder(column: $table.why, builder: (column) => column);

  GeneratedColumn<int> get thumbs =>
      $composableBuilder(column: $table.thumbs, builder: (column) => column);

  GeneratedColumn<String> get jobId =>
      $composableBuilder(column: $table.jobId, builder: (column) => column);

  GeneratedColumn<String> get renderStatus => $composableBuilder(
    column: $table.renderStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get renderNote => $composableBuilder(
    column: $table.renderNote,
    builder: (column) => column,
  );

  GeneratedColumn<String> get renderPath => $composableBuilder(
    column: $table.renderPath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get thumbPath =>
      $composableBuilder(column: $table.thumbPath, builder: (column) => column);
}

class $$OutfitsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $OutfitsTable,
          OutfitRow,
          $$OutfitsTableFilterComposer,
          $$OutfitsTableOrderingComposer,
          $$OutfitsTableAnnotationComposer,
          $$OutfitsTableCreateCompanionBuilder,
          $$OutfitsTableUpdateCompanionBuilder,
          (OutfitRow, BaseReferences<_$AppDb, $OutfitsTable, OutfitRow>),
          OutfitRow,
          PrefetchHooks Function()
        > {
  $$OutfitsTableTableManager(_$AppDb db, $OutfitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OutfitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OutfitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OutfitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> date = const Value.absent(),
                Value<String> genre = const Value.absent(),
                Value<String> topId = const Value.absent(),
                Value<String?> layerId = const Value.absent(),
                Value<String> bottomId = const Value.absent(),
                Value<String> footwearId = const Value.absent(),
                Value<int> seed = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> why = const Value.absent(),
                Value<int> thumbs = const Value.absent(),
                Value<String?> jobId = const Value.absent(),
                Value<String> renderStatus = const Value.absent(),
                Value<String> renderNote = const Value.absent(),
                Value<String?> renderPath = const Value.absent(),
                Value<String?> thumbPath = const Value.absent(),
              }) => OutfitsCompanion(
                id: id,
                date: date,
                genre: genre,
                topId: topId,
                layerId: layerId,
                bottomId: bottomId,
                footwearId: footwearId,
                seed: seed,
                status: status,
                why: why,
                thumbs: thumbs,
                jobId: jobId,
                renderStatus: renderStatus,
                renderNote: renderNote,
                renderPath: renderPath,
                thumbPath: thumbPath,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String date,
                required String genre,
                required String topId,
                Value<String?> layerId = const Value.absent(),
                required String bottomId,
                required String footwearId,
                required int seed,
                required String status,
                Value<String> why = const Value.absent(),
                Value<int> thumbs = const Value.absent(),
                Value<String?> jobId = const Value.absent(),
                Value<String> renderStatus = const Value.absent(),
                Value<String> renderNote = const Value.absent(),
                Value<String?> renderPath = const Value.absent(),
                Value<String?> thumbPath = const Value.absent(),
              }) => OutfitsCompanion.insert(
                id: id,
                date: date,
                genre: genre,
                topId: topId,
                layerId: layerId,
                bottomId: bottomId,
                footwearId: footwearId,
                seed: seed,
                status: status,
                why: why,
                thumbs: thumbs,
                jobId: jobId,
                renderStatus: renderStatus,
                renderNote: renderNote,
                renderPath: renderPath,
                thumbPath: thumbPath,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OutfitsTable, OutfitRow>(table),
                  BaseReferences<_$AppDb, $OutfitsTable, OutfitRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OutfitsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $OutfitsTable,
      OutfitRow,
      $$OutfitsTableFilterComposer,
      $$OutfitsTableOrderingComposer,
      $$OutfitsTableAnnotationComposer,
      $$OutfitsTableCreateCompanionBuilder,
      $$OutfitsTableUpdateCompanionBuilder,
      (OutfitRow, BaseReferences<_$AppDb, $OutfitsTable, OutfitRow>),
      OutfitRow,
      PrefetchHooks Function()
    >;
typedef $$ReservedTableCreateCompanionBuilder = ReservedCompanion Function({
  required String date,
  required String fromDate,
  required String topId,
  required String bottomId,
  required String footwearId,
  Value<int> rowid,
});
typedef $$ReservedTableUpdateCompanionBuilder = ReservedCompanion Function({
  Value<String> date,
  Value<String> fromDate,
  Value<String> topId,
  Value<String> bottomId,
  Value<String> footwearId,
  Value<int> rowid,
});

class $$ReservedTableFilterComposer extends Composer<_$AppDb, $ReservedTable> {
  $$ReservedTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fromDate => $composableBuilder(
    column: $table.fromDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get topId => $composableBuilder(
    column: $table.topId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bottomId => $composableBuilder(
    column: $table.bottomId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get footwearId => $composableBuilder(
    column: $table.footwearId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReservedTableOrderingComposer
    extends Composer<_$AppDb, $ReservedTable> {
  $$ReservedTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fromDate => $composableBuilder(
    column: $table.fromDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get topId => $composableBuilder(
    column: $table.topId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bottomId => $composableBuilder(
    column: $table.bottomId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get footwearId => $composableBuilder(
    column: $table.footwearId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReservedTableAnnotationComposer
    extends Composer<_$AppDb, $ReservedTable> {
  $$ReservedTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<String> get fromDate =>
      $composableBuilder(column: $table.fromDate, builder: (column) => column);

  GeneratedColumn<String> get topId =>
      $composableBuilder(column: $table.topId, builder: (column) => column);

  GeneratedColumn<String> get bottomId =>
      $composableBuilder(column: $table.bottomId, builder: (column) => column);

  GeneratedColumn<String> get footwearId => $composableBuilder(
    column: $table.footwearId,
    builder: (column) => column,
  );
}

class $$ReservedTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ReservedTable,
          ReservedRow,
          $$ReservedTableFilterComposer,
          $$ReservedTableOrderingComposer,
          $$ReservedTableAnnotationComposer,
          $$ReservedTableCreateCompanionBuilder,
          $$ReservedTableUpdateCompanionBuilder,
          (ReservedRow, BaseReferences<_$AppDb, $ReservedTable, ReservedRow>),
          ReservedRow,
          PrefetchHooks Function()
        > {
  $$ReservedTableTableManager(_$AppDb db, $ReservedTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReservedTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReservedTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReservedTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> date = const Value.absent(),
                Value<String> fromDate = const Value.absent(),
                Value<String> topId = const Value.absent(),
                Value<String> bottomId = const Value.absent(),
                Value<String> footwearId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReservedCompanion(
                date: date,
                fromDate: fromDate,
                topId: topId,
                bottomId: bottomId,
                footwearId: footwearId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String date,
                required String fromDate,
                required String topId,
                required String bottomId,
                required String footwearId,
                Value<int> rowid = const Value.absent(),
              }) => ReservedCompanion.insert(
                date: date,
                fromDate: fromDate,
                topId: topId,
                bottomId: bottomId,
                footwearId: footwearId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReservedTable, ReservedRow>(table),
                  BaseReferences<_$AppDb, $ReservedTable, ReservedRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReservedTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ReservedTable,
      ReservedRow,
      $$ReservedTableFilterComposer,
      $$ReservedTableOrderingComposer,
      $$ReservedTableAnnotationComposer,
      $$ReservedTableCreateCompanionBuilder,
      $$ReservedTableUpdateCompanionBuilder,
      (ReservedRow, BaseReferences<_$AppDb, $ReservedTable, ReservedRow>),
      ReservedRow,
      PrefetchHooks Function()
    >;
typedef $$IroningTasksTableCreateCompanionBuilder =
    IroningTasksCompanion Function({
      required String outfitDate,
      required String itemIds,
      required String message,
      Value<bool> done,
      required DateTime expiresAt,
      Value<int> rowid,
    });
typedef $$IroningTasksTableUpdateCompanionBuilder =
    IroningTasksCompanion Function({
      Value<String> outfitDate,
      Value<String> itemIds,
      Value<String> message,
      Value<bool> done,
      Value<DateTime> expiresAt,
      Value<int> rowid,
    });

class $$IroningTasksTableFilterComposer
    extends Composer<_$AppDb, $IroningTasksTable> {
  $$IroningTasksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get outfitDate => $composableBuilder(
    column: $table.outfitDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get itemIds => $composableBuilder(
    column: $table.itemIds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get message => $composableBuilder(
    column: $table.message,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get done => $composableBuilder(
    column: $table.done,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$IroningTasksTableOrderingComposer
    extends Composer<_$AppDb, $IroningTasksTable> {
  $$IroningTasksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get outfitDate => $composableBuilder(
    column: $table.outfitDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get itemIds => $composableBuilder(
    column: $table.itemIds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get message => $composableBuilder(
    column: $table.message,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get done => $composableBuilder(
    column: $table.done,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$IroningTasksTableAnnotationComposer
    extends Composer<_$AppDb, $IroningTasksTable> {
  $$IroningTasksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get outfitDate => $composableBuilder(
    column: $table.outfitDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get itemIds =>
      $composableBuilder(column: $table.itemIds, builder: (column) => column);

  GeneratedColumn<String> get message =>
      $composableBuilder(column: $table.message, builder: (column) => column);

  GeneratedColumn<bool> get done =>
      $composableBuilder(column: $table.done, builder: (column) => column);

  GeneratedColumn<DateTime> get expiresAt =>
      $composableBuilder(column: $table.expiresAt, builder: (column) => column);
}

class $$IroningTasksTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $IroningTasksTable,
          IroningRow,
          $$IroningTasksTableFilterComposer,
          $$IroningTasksTableOrderingComposer,
          $$IroningTasksTableAnnotationComposer,
          $$IroningTasksTableCreateCompanionBuilder,
          $$IroningTasksTableUpdateCompanionBuilder,
          (IroningRow, BaseReferences<_$AppDb, $IroningTasksTable, IroningRow>),
          IroningRow,
          PrefetchHooks Function()
        > {
  $$IroningTasksTableTableManager(_$AppDb db, $IroningTasksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$IroningTasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$IroningTasksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$IroningTasksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> outfitDate = const Value.absent(),
                Value<String> itemIds = const Value.absent(),
                Value<String> message = const Value.absent(),
                Value<bool> done = const Value.absent(),
                Value<DateTime> expiresAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => IroningTasksCompanion(
                outfitDate: outfitDate,
                itemIds: itemIds,
                message: message,
                done: done,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String outfitDate,
                required String itemIds,
                required String message,
                Value<bool> done = const Value.absent(),
                required DateTime expiresAt,
                Value<int> rowid = const Value.absent(),
              }) => IroningTasksCompanion.insert(
                outfitDate: outfitDate,
                itemIds: itemIds,
                message: message,
                done: done,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$IroningTasksTable, IroningRow>(table),
                  BaseReferences<_$AppDb, $IroningTasksTable, IroningRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$IroningTasksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $IroningTasksTable,
      IroningRow,
      $$IroningTasksTableFilterComposer,
      $$IroningTasksTableOrderingComposer,
      $$IroningTasksTableAnnotationComposer,
      $$IroningTasksTableCreateCompanionBuilder,
      $$IroningTasksTableUpdateCompanionBuilder,
      (IroningRow, BaseReferences<_$AppDb, $IroningTasksTable, IroningRow>),
      IroningRow,
      PrefetchHooks Function()
    >;
typedef $$PairRatingsTableCreateCompanionBuilder =
    PairRatingsCompanion Function({
      required String topId,
      required String bottomId,
      required int rating,
      Value<int> rowid,
    });
typedef $$PairRatingsTableUpdateCompanionBuilder =
    PairRatingsCompanion Function({
      Value<String> topId,
      Value<String> bottomId,
      Value<int> rating,
      Value<int> rowid,
    });

class $$PairRatingsTableFilterComposer
    extends Composer<_$AppDb, $PairRatingsTable> {
  $$PairRatingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get topId => $composableBuilder(
    column: $table.topId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bottomId => $composableBuilder(
    column: $table.bottomId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rating => $composableBuilder(
    column: $table.rating,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PairRatingsTableOrderingComposer
    extends Composer<_$AppDb, $PairRatingsTable> {
  $$PairRatingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get topId => $composableBuilder(
    column: $table.topId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bottomId => $composableBuilder(
    column: $table.bottomId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rating => $composableBuilder(
    column: $table.rating,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PairRatingsTableAnnotationComposer
    extends Composer<_$AppDb, $PairRatingsTable> {
  $$PairRatingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get topId =>
      $composableBuilder(column: $table.topId, builder: (column) => column);

  GeneratedColumn<String> get bottomId =>
      $composableBuilder(column: $table.bottomId, builder: (column) => column);

  GeneratedColumn<int> get rating =>
      $composableBuilder(column: $table.rating, builder: (column) => column);
}

class $$PairRatingsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $PairRatingsTable,
          PairRow,
          $$PairRatingsTableFilterComposer,
          $$PairRatingsTableOrderingComposer,
          $$PairRatingsTableAnnotationComposer,
          $$PairRatingsTableCreateCompanionBuilder,
          $$PairRatingsTableUpdateCompanionBuilder,
          (PairRow, BaseReferences<_$AppDb, $PairRatingsTable, PairRow>),
          PairRow,
          PrefetchHooks Function()
        > {
  $$PairRatingsTableTableManager(_$AppDb db, $PairRatingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PairRatingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PairRatingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PairRatingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> topId = const Value.absent(),
                Value<String> bottomId = const Value.absent(),
                Value<int> rating = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PairRatingsCompanion(
                topId: topId,
                bottomId: bottomId,
                rating: rating,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String topId,
                required String bottomId,
                required int rating,
                Value<int> rowid = const Value.absent(),
              }) => PairRatingsCompanion.insert(
                topId: topId,
                bottomId: bottomId,
                rating: rating,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PairRatingsTable, PairRow>(table),
                  BaseReferences<_$AppDb, $PairRatingsTable, PairRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PairRatingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $PairRatingsTable,
      PairRow,
      $$PairRatingsTableFilterComposer,
      $$PairRatingsTableOrderingComposer,
      $$PairRatingsTableAnnotationComposer,
      $$PairRatingsTableCreateCompanionBuilder,
      $$PairRatingsTableUpdateCompanionBuilder,
      (PairRow, BaseReferences<_$AppDb, $PairRatingsTable, PairRow>),
      PairRow,
      PrefetchHooks Function()
    >;
typedef $$KvTableCreateCompanionBuilder = KvCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$KvTableUpdateCompanionBuilder = KvCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$KvTableFilterComposer extends Composer<_$AppDb, $KvTable> {
  $$KvTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$KvTableOrderingComposer extends Composer<_$AppDb, $KvTable> {
  $$KvTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$KvTableAnnotationComposer extends Composer<_$AppDb, $KvTable> {
  $$KvTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$KvTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $KvTable,
          KvRow,
          $$KvTableFilterComposer,
          $$KvTableOrderingComposer,
          $$KvTableAnnotationComposer,
          $$KvTableCreateCompanionBuilder,
          $$KvTableUpdateCompanionBuilder,
          (KvRow, BaseReferences<_$AppDb, $KvTable, KvRow>),
          KvRow,
          PrefetchHooks Function()
        > {
  $$KvTableTableManager(_$AppDb db, $KvTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$KvTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$KvTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$KvTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => KvCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => KvCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$KvTable, KvRow>(table),
                  BaseReferences<_$AppDb, $KvTable, KvRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$KvTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $KvTable,
      KvRow,
      $$KvTableFilterComposer,
      $$KvTableOrderingComposer,
      $$KvTableAnnotationComposer,
      $$KvTableCreateCompanionBuilder,
      $$KvTableUpdateCompanionBuilder,
      (KvRow, BaseReferences<_$AppDb, $KvTable, KvRow>),
      KvRow,
      PrefetchHooks Function()
    >;

class $AppDbManager {
  final _$AppDb _db;
  $AppDbManager(this._db);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db, _db.categories);
  $$ItemsTableTableManager get items =>
      $$ItemsTableTableManager(_db, _db.items);
  $$WeekPlansTableTableManager get weekPlans =>
      $$WeekPlansTableTableManager(_db, _db.weekPlans);
  $$OutfitsTableTableManager get outfits =>
      $$OutfitsTableTableManager(_db, _db.outfits);
  $$ReservedTableTableManager get reserved =>
      $$ReservedTableTableManager(_db, _db.reserved);
  $$IroningTasksTableTableManager get ironingTasks =>
      $$IroningTasksTableTableManager(_db, _db.ironingTasks);
  $$PairRatingsTableTableManager get pairRatings =>
      $$PairRatingsTableTableManager(_db, _db.pairRatings);
  $$KvTableTableManager get kv => $$KvTableTableManager(_db, _db.kv);
}
