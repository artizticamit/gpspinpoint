import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'database/app_db.dart';
import 'maps/cluster_provider.dart';
import 'models/category.dart';
import 'models/collection.dart';
import 'models/pin.dart';
import 'models/pin_photo.dart';
import 'permissions/permissions_helper.dart';
import 'repositories/pin_repository.dart';
import 'services/location_service.dart';
import 'services/map_provider.dart';
import 'services/map_tiler_provider.dart';
import 'services/navigation_launcher_service.dart';
import 'storage/export_import_service.dart';
import 'storage/photos_service.dart';

final sharedPreferencesProvider = Provider<SharedPreferences?>((_) => null);

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  static const _prefsKey = 'pinpoint_theme_mode';
  final SharedPreferences? _prefs;

  ThemeModeNotifier(this._prefs) : super(_load(_prefs));

  static ThemeMode _load(SharedPreferences? prefs) {
    final value = prefs?.getString(_prefsKey);
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    await _prefs?.setString(_prefsKey, mode.name);
  }
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier(ref.watch(sharedPreferencesProvider));
});

final dbProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  db.seedCategories();
  ref.onDispose(db.close);
  return db;
});

final pinRepositoryProvider = Provider<PinRepository>(
  (ref) => PinRepository(ref.watch(dbProvider)),
);

final locationServiceProvider = Provider<LocationService>(
  (_) => LocationService(),
);

final permissionsHelperProvider = Provider<PermissionsHelper>(
  (_) => PermissionsHelper(),
);

final mapProviderProvider = Provider<MapProviderInterface>(
  (_) => MapTilerProvider(),
);

final clusterProviderProvider = Provider<ClusterProvider>(
  (_) => ClusterProvider(),
);

final exportImportServiceProvider = Provider<ExportImportService>(
  (ref) => ExportImportService(ref.watch(dbProvider)),
);

final photosServiceProvider = Provider<PhotosService>(
  (_) => PhotosService(),
);

final navigationLauncherProvider = Provider<NavigationLauncherService>(
  (_) => NavigationLauncherService(),
);

final currentPositionProvider = StateProvider<Position?>((_) => null);

final pinsStreamProvider = StreamProvider<List<Pin>>((ref) {
  return ref.watch(pinRepositoryProvider).watchAll(includeArchived: false);
});

final allPinsStreamProvider = StreamProvider<List<Pin>>((ref) {
  return ref.watch(pinRepositoryProvider).watchAll(includeArchived: true);
});

final categoriesStreamProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(pinRepositoryProvider).watchCategories();
});

final collectionsStreamProvider = StreamProvider<List<PinCollection>>((ref) {
  return ref.watch(pinRepositoryProvider).watchCollections();
});

final pinByIdStreamProvider = StreamProvider.family<Pin?, int>((ref, pinId) {
  return ref.watch(pinRepositoryProvider).watchById(pinId);
});

final pinPhotosStreamProvider =
    StreamProvider.family<List<PinPhoto>, int>((ref, pinId) {
  return ref.watch(pinRepositoryProvider).watchPhotosForPin(pinId);
});
