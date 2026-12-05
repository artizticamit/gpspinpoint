import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_db.g.dart';

@DataClassName('CategoryRow')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get icon => text().nullable()();
  IntColumn get colorValue => integer().nullable()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
}

@DataClassName('CollectionRow')
class Collections extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('PinRow')
class Pins extends Table {
  IntColumn get id => integer().autoIncrement()();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  RealColumn get accuracy => real()();
  RealColumn get altitude => real().nullable()();
  TextColumn get title => text().nullable()();
  TextColumn get description => text().nullable()();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();
  IntColumn get collectionId => integer()
      .nullable()
      .references(Collections, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
}

@DataClassName('PinPhotoRow')
class PinPhotos extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get pinId =>
      integer().references(Pins, #id, onDelete: KeyAction.cascade)();
  TextColumn get filePath => text()();
  TextColumn get caption => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(tables: [Pins, Categories, Collections, PinPhotos])
class AppDatabase extends _$AppDatabase {
  /// Default constructor uses a file-backed DB suitable for production.
  AppDatabase() : super(_openConnection());

  /// Allows injecting a QueryExecutor (e.g., an in-memory DB for tests).
  AppDatabase.connect(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(collections);
            await m.createTable(pinPhotos);
            await m.addColumn(pins, pins.collectionId);
            await m.addColumn(categories, categories.colorValue);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<int> insertPin(Insertable<PinRow> pin) => into(pins).insert(pin);

  Future<List<PinRow>> getRecentPins({int limit = 20}) {
    return (select(pins)
          ..orderBy([
            (t) => OrderingTerm.desc(t.createdAt),
            (t) => OrderingTerm.desc(t.id),
          ])
          ..limit(limit))
        .get();
  }

  Future<PinRow?> getPinById(int id) async {
    return (select(pins)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<bool> updatePinData(Insertable<PinRow> pin) =>
      update(pins).replace(pin);

  Future<int> deletePinById(int id) =>
      (delete(pins)..where((t) => t.id.equals(id))).go();

  Future<void> seedCategories() async {
    final existing = await select(categories).get();
    if (existing.isNotEmpty) return;

    const seed = [
      ('Favorite', 'star', 0xFFE53935),
      ('Parking', 'local_parking', 0xFF1E88E5),
      ('Food', 'restaurant', 0xFFFB8C00),
      ('Personal', 'person', 0xFF8E24AA),
      ('Work', 'work', 0xFF546E7A),
      ('Travel', 'flight', 0xFF00897B),
      ('Important', 'priority_high', 0xFFD81B60),
      ('Other', 'place', 0xFF43A047),
    ];

    await batch((b) {
      b.insertAll(
        categories,
        seed
            .map(
              (entry) => CategoriesCompanion.insert(
                name: entry.$1,
                icon: Value(entry.$2),
                colorValue: Value(entry.$3),
                isDefault: const Value(true),
              ),
            )
            .toList(),
      );
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'pinpoint.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
