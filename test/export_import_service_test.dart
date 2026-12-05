import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinpoint/database/app_db.dart';
import 'package:pinpoint/models/category.dart';
import 'package:pinpoint/models/collection.dart';
import 'package:pinpoint/models/pin.dart';
import 'package:pinpoint/repositories/pin_repository.dart';
import 'package:pinpoint/storage/export_import_service.dart';

void main() {
  late AppDatabase db;
  late PinRepository repo;
  late ExportImportService svc;

  setUp(() async {
    db = AppDatabase.connect(NativeDatabase.memory());
    repo = PinRepository(db);
    svc = ExportImportService(db);
    await db.seedCategories();
  });

  tearDown(() async {
    await db.close();
  });

  test('exports and re-imports JSON envelope with categories and collections',
      () async {
    final catId = await repo.addCategory(
      const Category(name: 'Lookout', icon: 'camera', colorValue: 0xFF00897B),
    );
    final colId = await repo.addCollection(
      PinCollection(
        name: 'Coastline',
        createdAt: DateTime(2026, 3, 1),
      ),
    );
    await repo.addPin(
      Pin(
        latitude: 36.6002,
        longitude: -121.8947,
        accuracy: 4.5,
        title: 'Monterey Point',
        description: 'Ocean overlook',
        categoryId: catId,
        collectionId: colId,
        createdAt: DateTime(2026, 3, 2),
        updatedAt: DateTime(2026, 3, 2),
      ),
    );

    final exported = await svc.exportJson();

    // Import into a fresh DB.
    final db2 = AppDatabase.connect(NativeDatabase.memory());
    await db2.seedCategories();
    final repo2 = PinRepository(db2);
    final svc2 = ExportImportService(db2);

    final res = await svc2.importJson(exported);
    expect(res.errors, isEmpty);
    expect(res.importedPins, 1);
    expect(res.createdCategories, 1);
    expect(res.createdCollections, 1);

    final importedPins = await repo2.getAll();
    expect(importedPins.length, 1);
    expect(importedPins.first.title, 'Monterey Point');
    expect(importedPins.first.categoryId, isNotNull);
    expect(importedPins.first.collectionId, isNotNull);

    // Duplicate skip check
    final resSkip = await svc2.importJson(
      exported,
      strategy: ImportConflictStrategy.skipDuplicates,
    );
    expect(resSkip.skippedPins, 1);
    expect(resSkip.importedPins, 0);

    // Import as new
    final resNew = await svc2.importJson(
      exported,
      strategy: ImportConflictStrategy.importAsNew,
    );
    expect(resNew.importedPins, 1);
    expect((await repo2.getAll()).length, 2);

    await db2.close();
  });

  test('exports and imports GeoJSON FeatureCollection', () async {
    await repo.addPin(
      Pin(
        latitude: 48.8566,
        longitude: 2.3522,
        accuracy: 6.0,
        title: 'Paris Center',
        createdAt: DateTime(2026, 4, 1),
        updatedAt: DateTime(2026, 4, 1),
      ),
    );

    final geoJson = await svc.exportGeoJson();
    final decoded = jsonDecode(geoJson) as Map<String, dynamic>;
    expect(decoded['type'], 'FeatureCollection');
    expect((decoded['features'] as List).length, 1);

    final db2 = AppDatabase.connect(NativeDatabase.memory());
    final svc2 = ExportImportService(db2);
    final res = await svc2.importJson(geoJson);
    expect(res.errors, isEmpty);
    expect(res.importedPins, 1);
    await db2.close();
  });

  test('validates invalid JSON and out-of-range coordinates', () async {
    final badJsonRes = await svc.importJson('{not valid');
    expect(badJsonRes.errors, isNotEmpty);

    final badCoords = jsonEncode([
      {'latitude': 95.0, 'longitude': 10.0, 'title': 'Invalid Lat'},
      {'latitude': 10.0, 'longitude': -190.0, 'title': 'Invalid Lng'},
      {'latitude': 12.0, 'longitude': 34.0, 'title': 'Valid'},
    ]);
    final res = await svc.importJson(badCoords);
    expect(res.importedPins, 1);
    expect(res.errors.length, 2);
  });

  test('saveExportFile writes file to directory', () async {
    final tempDir = await Directory.systemTemp.createTemp('pinpoint_export_');
    addTearDown(() => tempDir.delete(recursive: true));

    final customSvc = ExportImportService(
      db,
      directoryProvider: () async => tempDir,
    );
    final content = await customSvc.exportJson();
    final file = await customSvc.saveExportFile(content);
    expect(await file.exists(), isTrue);
    expect(await file.readAsString(), content);
  });
}
