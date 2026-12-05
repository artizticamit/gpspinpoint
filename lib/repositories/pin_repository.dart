import 'package:drift/drift.dart' as d;

import '../database/app_db.dart';
import '../models/category.dart';
import '../models/collection.dart';
import '../models/pin.dart';
import '../models/pin_photo.dart';
import '../utils/geo_utils.dart';

class PinDistance {
  final Pin pin;
  final double distanceMeters;

  const PinDistance({required this.pin, required this.distanceMeters});
}

class DatabaseStats {
  final int totalPins;
  final int activePins;
  final int archivedPins;
  final int categoriesCount;
  final int collectionsCount;
  final int photosCount;

  const DatabaseStats({
    required this.totalPins,
    required this.activePins,
    required this.archivedPins,
    required this.categoriesCount,
    required this.collectionsCount,
    required this.photosCount,
  });
}

class PinRepository {
  final AppDatabase db;

  PinRepository(this.db);

  Pin _mapPin(PinRow r) => Pin(
        id: r.id,
        latitude: r.latitude,
        longitude: r.longitude,
        altitude: r.altitude,
        accuracy: r.accuracy,
        title: r.title,
        description: r.description,
        categoryId: r.categoryId,
        collectionId: r.collectionId,
        createdAt: r.createdAt,
        updatedAt: r.updatedAt,
        isArchived: r.isArchived,
      );

  Category _mapCategory(CategoryRow r) => Category(
        id: r.id,
        name: r.name,
        icon: r.icon,
        colorValue: r.colorValue,
        isDefault: r.isDefault,
      );

  PinCollection _mapCollection(CollectionRow r) => PinCollection(
        id: r.id,
        name: r.name,
        description: r.description,
        createdAt: r.createdAt,
      );

  PinPhoto _mapPhoto(PinPhotoRow r) => PinPhoto(
        id: r.id,
        pinId: r.pinId,
        filePath: r.filePath,
        caption: r.caption,
        createdAt: r.createdAt,
      );

  // -------------------- Pins --------------------

  Future<int> addPin(Pin p) async {
    final companion = PinsCompanion.insert(
      latitude: p.latitude,
      longitude: p.longitude,
      accuracy: p.accuracy,
      altitude: d.Value(p.altitude),
      title: d.Value(p.title),
      description: d.Value(p.description),
      categoryId: d.Value(p.categoryId),
      collectionId: d.Value(p.collectionId),
      createdAt: d.Value(p.createdAt),
      updatedAt: d.Value(p.updatedAt),
      isArchived: d.Value(p.isArchived),
    );
    return db.into(db.pins).insert(companion);
  }

  Future<List<Pin>> getRecent({
    int limit = 50,
    bool includeArchived = false,
  }) async {
    final query = db.select(db.pins);
    if (!includeArchived) {
      query.where((t) => t.isArchived.equals(false));
    }
    query
      ..orderBy([
        (t) => d.OrderingTerm.desc(t.createdAt),
        (t) => d.OrderingTerm.desc(t.id),
      ])
      ..limit(limit);
    final rows = await query.get();
    return rows.map(_mapPin).toList();
  }

  Future<List<Pin>> getAll({bool includeArchived = true}) async {
    final query = db.select(db.pins);
    if (!includeArchived) {
      query.where((t) => t.isArchived.equals(false));
    }
    query.orderBy([
      (t) => d.OrderingTerm.desc(t.createdAt),
      (t) => d.OrderingTerm.desc(t.id),
    ]);
    final rows = await query.get();
    return rows.map(_mapPin).toList();
  }

  Stream<List<Pin>> watchAll({bool includeArchived = false}) {
    final query = db.select(db.pins);
    if (!includeArchived) {
      query.where((t) => t.isArchived.equals(false));
    }
    query.orderBy([
      (t) => d.OrderingTerm.desc(t.createdAt),
      (t) => d.OrderingTerm.desc(t.id),
    ]);
    return query.watch().map((rows) => rows.map(_mapPin).toList());
  }

  Future<Pin?> getById(int id) async {
    final r = await db.getPinById(id);
    if (r == null) return null;
    return _mapPin(r);
  }

  Stream<Pin?> watchById(int id) {
    return (db.select(db.pins)..where((t) => t.id.equals(id)))
        .watchSingleOrNull()
        .map((r) => r == null ? null : _mapPin(r));
  }

  Future<int> delete(int id) => db.deletePinById(id);

  Future<bool> update(Pin pin) async {
    if (pin.id == null) throw StateError('Pin id required for update');
    final companion = PinsCompanion(
      id: d.Value(pin.id!),
      latitude: d.Value(pin.latitude),
      longitude: d.Value(pin.longitude),
      accuracy: d.Value(pin.accuracy),
      altitude: d.Value(pin.altitude),
      title: d.Value(pin.title),
      description: d.Value(pin.description),
      categoryId: d.Value(pin.categoryId),
      collectionId: d.Value(pin.collectionId),
      createdAt: d.Value(pin.createdAt),
      updatedAt: d.Value(pin.updatedAt),
      isArchived: d.Value(pin.isArchived),
    );
    return db.update(db.pins).replace(companion);
  }

  Future<bool> setArchived(int id, bool isArchived) async {
    final existing = await getById(id);
    if (existing == null) return false;
    return update(
      existing.copyWith(
        isArchived: isArchived,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<List<Pin>> search(
    String q, {
    int? categoryId,
    int? collectionId,
    bool includeArchived = false,
  }) async {
    final trimmed = q.trim();
    final query = db.select(db.pins);
    query.where((t) {
      d.Expression<bool> expr = const d.Constant(true);
      if (!includeArchived) {
        expr = expr & t.isArchived.equals(false);
      }
      if (categoryId != null) {
        expr = expr & t.categoryId.equals(categoryId);
      }
      if (collectionId != null) {
        expr = expr & t.collectionId.equals(collectionId);
      }
      if (trimmed.isNotEmpty) {
        final like = '%${trimmed.replaceAll('%', '')}%';
        expr = expr & (t.title.like(like) | t.description.like(like));
      }
      return expr;
    });
    query.orderBy([
      (t) => d.OrderingTerm.desc(t.createdAt),
      (t) => d.OrderingTerm.desc(t.id),
    ]);
    final results = await query.get();
    return results.map(_mapPin).toList();
  }

  Future<List<PinDistance>> getNearby(
    double latitude,
    double longitude, {
    double radiusMeters = 5000,
    int limit = 50,
    bool includeArchived = false,
  }) async {
    final pins = await getAll(includeArchived: includeArchived);
    final withDistance = <PinDistance>[];
    for (final p in pins) {
      final dist = GeoUtils.distanceMeters(
        latitude,
        longitude,
        p.latitude,
        p.longitude,
      );
      if (dist <= radiusMeters) {
        withDistance.add(PinDistance(pin: p, distanceMeters: dist));
      }
    }
    withDistance.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
    if (withDistance.length > limit) {
      return withDistance.sublist(0, limit);
    }
    return withDistance;
  }

  // -------------------- Categories --------------------

  Future<List<Category>> getCategories() async {
    final rows = await (db.select(db.categories)
          ..orderBy([(t) => d.OrderingTerm.asc(t.id)]))
        .get();
    return rows.map(_mapCategory).toList();
  }

  Stream<List<Category>> watchCategories() {
    return (db.select(db.categories)
          ..orderBy([(t) => d.OrderingTerm.asc(t.id)]))
        .watch()
        .map((rows) => rows.map(_mapCategory).toList());
  }

  Future<int> addCategory(Category category) {
    return db.into(db.categories).insert(
          CategoriesCompanion.insert(
            name: category.name.trim(),
            icon: d.Value(category.icon),
            colorValue: d.Value(category.colorValue),
            isDefault: d.Value(category.isDefault),
          ),
        );
  }

  Future<bool> updateCategory(Category category) {
    if (category.id == null) throw StateError('Category id required for update');
    return db.update(db.categories).replace(
          CategoriesCompanion(
            id: d.Value(category.id!),
            name: d.Value(category.name.trim()),
            icon: d.Value(category.icon),
            colorValue: d.Value(category.colorValue),
            isDefault: d.Value(category.isDefault),
          ),
        );
  }

  Future<int> deleteCategory(int id) {
    return (db.delete(db.categories)..where((t) => t.id.equals(id))).go();
  }

  // -------------------- Collections --------------------

  Future<List<PinCollection>> getCollections() async {
    final rows = await (db.select(db.collections)
          ..orderBy([(t) => d.OrderingTerm.asc(t.name)]))
        .get();
    return rows.map(_mapCollection).toList();
  }

  Stream<List<PinCollection>> watchCollections() {
    return (db.select(db.collections)
          ..orderBy([(t) => d.OrderingTerm.asc(t.name)]))
        .watch()
        .map((rows) => rows.map(_mapCollection).toList());
  }

  Future<int> addCollection(PinCollection collection) {
    return db.into(db.collections).insert(
          CollectionsCompanion.insert(
            name: collection.name.trim(),
            description: d.Value(collection.description),
            createdAt: d.Value(collection.createdAt),
          ),
        );
  }

  Future<bool> updateCollection(PinCollection collection) {
    if (collection.id == null) {
      throw StateError('Collection id required for update');
    }
    return db.update(db.collections).replace(
          CollectionsCompanion(
            id: d.Value(collection.id!),
            name: d.Value(collection.name.trim()),
            description: d.Value(collection.description),
            createdAt: d.Value(collection.createdAt),
          ),
        );
  }

  Future<int> deleteCollection(int id) {
    return (db.delete(db.collections)..where((t) => t.id.equals(id))).go();
  }

  // -------------------- Photos --------------------

  Future<List<PinPhoto>> getPhotosForPin(int pinId) async {
    final rows = await (db.select(db.pinPhotos)
          ..where((t) => t.pinId.equals(pinId))
          ..orderBy([(t) => d.OrderingTerm.desc(t.createdAt)]))
        .get();
    return rows.map(_mapPhoto).toList();
  }

  Stream<List<PinPhoto>> watchPhotosForPin(int pinId) {
    return (db.select(db.pinPhotos)
          ..where((t) => t.pinId.equals(pinId))
          ..orderBy([(t) => d.OrderingTerm.desc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map(_mapPhoto).toList());
  }

  Future<int> addPhoto(PinPhoto photo) {
    return db.into(db.pinPhotos).insert(
          PinPhotosCompanion.insert(
            pinId: photo.pinId,
            filePath: photo.filePath,
            caption: d.Value(photo.caption),
            createdAt: d.Value(photo.createdAt),
          ),
        );
  }

  Future<int> deletePhoto(int id) {
    return (db.delete(db.pinPhotos)..where((t) => t.id.equals(id))).go();
  }

  // -------------------- Stats --------------------

  Future<DatabaseStats> getStats() async {
    final allPins = await db.select(db.pins).get();
    final cats = await db.select(db.categories).get();
    final cols = await db.select(db.collections).get();
    final photos = await db.select(db.pinPhotos).get();
    final archived = allPins.where((p) => p.isArchived).length;
    return DatabaseStats(
      totalPins: allPins.length,
      activePins: allPins.length - archived,
      archivedPins: archived,
      categoriesCount: cats.length,
      collectionsCount: cols.length,
      photosCount: photos.length,
    );
  }
}
