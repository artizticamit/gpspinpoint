import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinpoint/database/app_db.dart';
import 'package:pinpoint/models/category.dart';
import 'package:pinpoint/models/collection.dart';
import 'package:pinpoint/models/pin.dart';
import 'package:pinpoint/models/pin_photo.dart';
import 'package:pinpoint/repositories/pin_repository.dart';

void main() {
  late AppDatabase db;
  late PinRepository repo;

  setUp(() async {
    db = AppDatabase.connect(NativeDatabase.memory());
    repo = PinRepository(db);
    await db.seedCategories();
  });

  tearDown(() async {
    await db.close();
  });

  test('seedCategories is idempotent and creates defaults', () async {
    final first = await repo.getCategories();
    expect(first.length, 8);
    await db.seedCategories();
    final second = await repo.getCategories();
    expect(second.length, 8);
  });

  test('full pin CRUD, search, archive, and update', () async {
    final cats = await repo.getCategories();
    final now = DateTime(2026, 6, 1, 12, 0);

    final id1 = await repo.addPin(
      Pin(
        latitude: 37.7749,
        longitude: -122.4194,
        accuracy: 5.0,
        title: 'Coffee Spot',
        description: 'Great espresso',
        categoryId: cats.first.id,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final id2 = await repo.addPin(
      Pin(
        latitude: 37.7849,
        longitude: -122.4094,
        accuracy: 12.0,
        title: 'Trailhead Parking',
        description: 'Free lot near gate',
        createdAt: now.add(const Duration(minutes: 5)),
        updatedAt: now.add(const Duration(minutes: 5)),
      ),
    );

    final fetched = await repo.getById(id1);
    expect(fetched, isNotNull);
    expect(fetched!.title, 'Coffee Spot');

    final searchResults = await repo.search('espresso');
    expect(searchResults.length, 1);
    expect(searchResults.first.id, id1);

    final updatedOk = await repo.update(
      fetched.copyWith(
        title: 'Updated Coffee',
        clearCategoryId: true,
        updatedAt: now.add(const Duration(minutes: 10)),
      ),
    );
    expect(updatedOk, isTrue);

    final refetched = await repo.getById(id1);
    expect(refetched!.title, 'Updated Coffee');
    expect(refetched.categoryId, isNull);

    await repo.setArchived(id2, true);
    final active = await repo.getRecent(includeArchived: false);
    expect(active.map((p) => p.id), [id1]);

    final deleted = await repo.delete(id1);
    expect(deleted, 1);
    expect(await repo.getById(id1), isNull);
  });

  test('getNearby sorts by distance and respects radius', () async {
    final now = DateTime.now();
    await repo.addPin(
      Pin(
        latitude: 37.7755,
        longitude: -122.4194,
        accuracy: 5,
        title: 'Very Close',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.addPin(
      Pin(
        latitude: 37.7900,
        longitude: -122.4194,
        accuracy: 5,
        title: 'Medium',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.addPin(
      Pin(
        latitude: 38.5000,
        longitude: -122.4194,
        accuracy: 5,
        title: 'Far Away',
        createdAt: now,
        updatedAt: now,
      ),
    );

    final nearby = await repo.getNearby(
      37.7749,
      -122.4194,
      radiusMeters: 3000,
    );
    expect(nearby.map((e) => e.pin.title), ['Very Close', 'Medium']);
    expect(nearby.first.distanceMeters, lessThan(nearby.last.distanceMeters));
  });

  test('categories, collections, photos, and cascade/setNull rules', () async {
    final catId = await repo.addCategory(
      const Category(name: 'Camping', icon: 'hiking', colorValue: 0xFF00897B),
    );
    final colId = await repo.addCollection(
      PinCollection(
        name: 'Sierra Trip',
        description: 'Summer 2026',
        createdAt: DateTime(2026, 7, 1),
      ),
    );

    final pinId = await repo.addPin(
      Pin(
        latitude: 37.8651,
        longitude: -119.5383,
        accuracy: 4.0,
        title: 'Yosemite Camp',
        categoryId: catId,
        collectionId: colId,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );

    final photoId = await repo.addPhoto(
      PinPhoto(
        pinId: pinId,
        filePath: '/tmp/camp.jpg',
        caption: 'Sunset view',
        createdAt: DateTime.now(),
      ),
    );
    expect(photoId, greaterThan(0));
    expect((await repo.getPhotosForPin(pinId)).length, 1);

    var stats = await repo.getStats();
    expect(stats.activePins, 1);
    expect(stats.collectionsCount, 1);
    expect(stats.photosCount, 1);

    // Deleting collection sets collectionId to null without deleting pin.
    await repo.deleteCollection(colId);
    final afterColDelete = await repo.getById(pinId);
    expect(afterColDelete, isNotNull);
    expect(afterColDelete!.collectionId, isNull);

    // Deleting pin cascades to photos.
    await repo.delete(pinId);
    expect(await repo.getPhotosForPin(pinId), isEmpty);
  });
}
