import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/app_db.dart';
import '../models/category.dart';
import '../models/collection.dart';
import '../models/pin.dart';
import '../repositories/pin_repository.dart';
import '../utils/geo_utils.dart';

enum ImportConflictStrategy {
  skipDuplicates,
  overwriteExisting,
  importAsNew,
}

class ImportResult {
  final int importedPins;
  final int updatedPins;
  final int skippedPins;
  final int createdCategories;
  final int createdCollections;
  final List<String> errors;

  const ImportResult({
    required this.importedPins,
    required this.updatedPins,
    required this.skippedPins,
    required this.createdCategories,
    required this.createdCollections,
    required this.errors,
  });

  int get totalProcessed => importedPins + updatedPins + skippedPins;
}

class ExportImportService {
  final AppDatabase db;
  final PinRepository _repo;
  final Future<Directory> Function()? _directoryProvider;

  ExportImportService(
    this.db, {
    Future<Directory> Function()? directoryProvider,
  })  : _repo = PinRepository(db),
        _directoryProvider = directoryProvider;

  Future<String> exportJson({bool includeArchived = true}) async {
    final pins = await _repo.getAll(includeArchived: includeArchived);
    final categories = await _repo.getCategories();
    final collections = await _repo.getCollections();

    final payload = {
      'version': 1,
      'app': 'PinPoint',
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'categories': categories.map((c) => c.toJson()).toList(),
      'collections': collections.map((c) => c.toJson()).toList(),
      'pins': pins.map((p) => p.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<String> exportGeoJson({bool includeArchived = false}) async {
    final pins = await _repo.getAll(includeArchived: includeArchived);
    final categories = {
      for (final c in await _repo.getCategories()) c.id: c.name,
    };
    final collections = {
      for (final c in await _repo.getCollections()) c.id: c.name,
    };

    final features = pins.map((pin) {
      return {
        'type': 'Feature',
        'geometry': {
          'type': 'Point',
          'coordinates': [
            pin.longitude,
            pin.latitude,
            if (pin.altitude != null) pin.altitude,
          ],
        },
        'properties': {
          'id': pin.id,
          'title': pin.title,
          'description': pin.description,
          'accuracy': pin.accuracy,
          'category': pin.categoryId != null ? categories[pin.categoryId] : null,
          'collection':
              pin.collectionId != null ? collections[pin.collectionId] : null,
          'createdAt': pin.createdAt.toIso8601String(),
          'updatedAt': pin.updatedAt.toIso8601String(),
          'isArchived': pin.isArchived,
        },
      };
    }).toList();

    final featureCollection = {
      'type': 'FeatureCollection',
      'features': features,
    };
    return const JsonEncoder.withIndent('  ').convert(featureCollection);
  }

  Future<File> saveExportFile(
    String content, {
    String prefix = 'pinpoint_export',
    String extension = 'json',
  }) async {
    final dirProvider = _directoryProvider;
    final baseDir = dirProvider != null
        ? await dirProvider()
        : await getApplicationDocumentsDirectory();
    final exportDir = Directory(p.join(baseDir.path, 'exports'));
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final file = File(p.join(exportDir.path, '${prefix}_$timestamp.$extension'));
    return file.writeAsString(content);
  }

  Future<ImportResult> importJson(
    String jsonContent, {
    ImportConflictStrategy strategy = ImportConflictStrategy.skipDuplicates,
  }) async {
    final errors = <String>[];
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonContent);
    } catch (e) {
      return ImportResult(
        importedPins: 0,
        updatedPins: 0,
        skippedPins: 0,
        createdCategories: 0,
        createdCollections: 0,
        errors: ['Invalid JSON format: $e'],
      );
    }

    List<dynamic> rawPins = const [];
    List<dynamic> rawCategories = const [];
    List<dynamic> rawCollections = const [];

    if (decoded is List) {
      rawPins = decoded;
    } else if (decoded is Map<String, dynamic>) {
      if (decoded['pins'] is List) {
        rawPins = decoded['pins'] as List;
      } else if (decoded['type'] == 'FeatureCollection' &&
          decoded['features'] is List) {
        return _importGeoJsonFeatures(
          decoded['features'] as List,
          strategy: strategy,
        );
      } else {
        return const ImportResult(
          importedPins: 0,
          updatedPins: 0,
          skippedPins: 0,
          createdCategories: 0,
          createdCollections: 0,
          errors: ['JSON object must contain a "pins" list.'],
        );
      }
      if (decoded['categories'] is List) {
        rawCategories = decoded['categories'] as List;
      }
      if (decoded['collections'] is List) {
        rawCollections = decoded['collections'] as List;
      }
    } else {
      return const ImportResult(
        importedPins: 0,
        updatedPins: 0,
        skippedPins: 0,
        createdCategories: 0,
        createdCollections: 0,
        errors: ['Root JSON value must be an object or array.'],
      );
    }

    // Build category ID remap (oldId -> localId)
    final existingCategories = await _repo.getCategories();
    final categoryByName = <String, Category>{
      for (final c in existingCategories) c.name.toLowerCase(): c,
    };
    final categoryIdMap = <int, int>{};
    var createdCategories = 0;

    for (final raw in rawCategories) {
      if (raw is! Map<String, dynamic>) continue;
      final name = (raw['name'] as String?)?.trim();
      if (name == null || name.isEmpty) continue;
      final oldId = (raw['id'] as num?)?.toInt();
      final match = categoryByName[name.toLowerCase()];
      if (match != null && match.id != null) {
        if (oldId != null) categoryIdMap[oldId] = match.id!;
      } else {
        final newId = await _repo.addCategory(
          Category(
            name: name,
            icon: raw['icon'] as String?,
            colorValue: (raw['colorValue'] as num?)?.toInt(),
            isDefault: false,
          ),
        );
        createdCategories++;
        categoryByName[name.toLowerCase()] = Category(id: newId, name: name);
        if (oldId != null) categoryIdMap[oldId] = newId;
      }
    }

    // Build collection ID remap
    final existingCollections = await _repo.getCollections();
    final collectionByName = <String, PinCollection>{
      for (final c in existingCollections) c.name.toLowerCase(): c,
    };
    final collectionIdMap = <int, int>{};
    var createdCollections = 0;

    for (final raw in rawCollections) {
      if (raw is! Map<String, dynamic>) continue;
      final name = (raw['name'] as String?)?.trim();
      if (name == null || name.isEmpty) continue;
      final oldId = (raw['id'] as num?)?.toInt();
      final match = collectionByName[name.toLowerCase()];
      if (match != null && match.id != null) {
        if (oldId != null) collectionIdMap[oldId] = match.id!;
      } else {
        final createdAt = _parseDateTime(raw['createdAt']) ?? DateTime.now();
        final newId = await _repo.addCollection(
          PinCollection(
            name: name,
            description: raw['description'] as String?,
            createdAt: createdAt,
          ),
        );
        createdCollections++;
        collectionByName[name.toLowerCase()] =
            PinCollection(id: newId, name: name, createdAt: createdAt);
        if (oldId != null) collectionIdMap[oldId] = newId;
      }
    }

    return _insertValidatedPins(
      rawPins,
      strategy: strategy,
      categoryIdMap: categoryIdMap,
      collectionIdMap: collectionIdMap,
      createdCategories: createdCategories,
      createdCollections: createdCollections,
      errors: errors,
    );
  }

  Future<ImportResult> _importGeoJsonFeatures(
    List<dynamic> features, {
    required ImportConflictStrategy strategy,
  }) async {
    final normalizedPins = <Map<String, dynamic>>[];
    final errors = <String>[];
    for (var i = 0; i < features.length; i++) {
      final f = features[i];
      if (f is! Map<String, dynamic>) {
        errors.add('Feature #$i is not a JSON object.');
        continue;
      }
      final geom = f['geometry'];
      if (geom is! Map<String, dynamic> ||
          geom['type'] != 'Point' ||
          geom['coordinates'] is! List) {
        errors.add('Feature #$i does not have a valid Point geometry.');
        continue;
      }
      final coords = geom['coordinates'] as List;
      if (coords.length < 2 || coords[0] is! num || coords[1] is! num) {
        errors.add('Feature #$i has invalid coordinates.');
        continue;
      }
      final props = (f['properties'] as Map<String, dynamic>?) ?? const {};
      normalizedPins.add({
        'id': props['id'],
        'longitude': (coords[0] as num).toDouble(),
        'latitude': (coords[1] as num).toDouble(),
        if (coords.length >= 3 && coords[2] is num)
          'altitude': (coords[2] as num).toDouble(),
        'accuracy': (props['accuracy'] as num?)?.toDouble() ?? 10.0,
        'title': props['title'] ?? props['name'],
        'description': props['description'],
        'createdAt': props['createdAt'],
        'updatedAt': props['updatedAt'],
        'isArchived': props['isArchived'] ?? false,
      });
    }

    return _insertValidatedPins(
      normalizedPins,
      strategy: strategy,
      categoryIdMap: const {},
      collectionIdMap: const {},
      createdCategories: 0,
      createdCollections: 0,
      errors: errors,
    );
  }

  Future<ImportResult> _insertValidatedPins(
    List<dynamic> rawPins, {
    required ImportConflictStrategy strategy,
    required Map<int, int> categoryIdMap,
    required Map<int, int> collectionIdMap,
    required int createdCategories,
    required int createdCollections,
    required List<String> errors,
  }) async {
    final existingPins = await _repo.getAll(includeArchived: true);
    var imported = 0;
    var updated = 0;
    var skipped = 0;

    for (var i = 0; i < rawPins.length; i++) {
      final item = rawPins[i];
      if (item is! Map<String, dynamic>) {
        errors.add('Pin #$i is not a valid object.');
        continue;
      }
      final latRaw = item['latitude'];
      final lngRaw = item['longitude'];
      if (latRaw is! num || lngRaw is! num) {
        errors.add('Pin #$i is missing numeric latitude/longitude.');
        continue;
      }
      final lat = latRaw.toDouble();
      final lng = lngRaw.toDouble();
      if (!GeoUtils.isValidLatitude(lat) || !GeoUtils.isValidLongitude(lng)) {
        errors.add('Pin #$i has out-of-range coordinates ($lat, $lng).');
        continue;
      }

      final now = DateTime.now();
      final createdAt = _parseDateTime(item['createdAt']) ?? now;
      final updatedAt = _parseDateTime(item['updatedAt']) ?? createdAt;
      final accuracy = (item['accuracy'] as num?)?.toDouble() ?? 0.0;
      final altitude = (item['altitude'] as num?)?.toDouble();
      final rawCatId = (item['categoryId'] as num?)?.toInt();
      final rawColId = (item['collectionId'] as num?)?.toInt();
      final mappedCatId =
          rawCatId != null ? (categoryIdMap[rawCatId] ?? rawCatId) : null;
      final mappedColId =
          rawColId != null ? (collectionIdMap[rawColId] ?? rawColId) : null;

      final candidate = Pin(
        latitude: lat,
        longitude: lng,
        altitude: altitude,
        accuracy: accuracy < 0 ? 0.0 : accuracy,
        title: item['title'] as String?,
        description: item['description'] as String?,
        categoryId: mappedCatId,
        collectionId: mappedColId,
        createdAt: createdAt,
        updatedAt: updatedAt,
        isArchived: (item['isArchived'] as bool?) ?? false,
      );

      final duplicate = _findDuplicate(existingPins, candidate);
      if (duplicate != null && strategy != ImportConflictStrategy.importAsNew) {
        if (strategy == ImportConflictStrategy.skipDuplicates) {
          skipped++;
          continue;
        }
        if (strategy == ImportConflictStrategy.overwriteExisting &&
            duplicate.id != null) {
          await _repo.update(candidate.copyWith(id: duplicate.id));
          updated++;
          continue;
        }
      }

      final newId = await _repo.addPin(candidate);
      existingPins.add(candidate.copyWith(id: newId));
      imported++;
    }

    return ImportResult(
      importedPins: imported,
      updatedPins: updated,
      skippedPins: skipped,
      createdCategories: createdCategories,
      createdCollections: createdCollections,
      errors: errors,
    );
  }

  Pin? _findDuplicate(List<Pin> existing, Pin candidate) {
    for (final p in existing) {
      final closeLat = (p.latitude - candidate.latitude).abs() < 1e-6;
      final closeLng = (p.longitude - candidate.longitude).abs() < 1e-6;
      final sameTitle = (p.title ?? '') == (candidate.title ?? '');
      final sameCreated =
          p.createdAt.difference(candidate.createdAt).abs().inSeconds <= 2;
      if (closeLat && closeLng && (sameTitle || sameCreated)) {
        return p;
      }
    }
    return null;
  }

  DateTime? _parseDateTime(dynamic value) {
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
