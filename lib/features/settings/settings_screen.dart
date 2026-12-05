import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:permission_handler/permission_handler.dart';

import '../../core/category_visuals.dart';
import '../../models/category.dart';
import '../../models/collection.dart';
import '../../providers.dart';
import '../../repositories/pin_repository.dart';
import '../../storage/export_import_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  PermissionStatus? _locationStatus;
  DatabaseStats? _stats;
  List<ml.OfflineRegion> _offlineRegions = const [];
  String? _offlineStatusMessage;
  double? _downloadProgress;

  @override
  void initState() {
    super.initState();
    _loadInitialInfo();
  }

  Future<void> _loadInitialInfo() async {
    await Future.wait([
      _refreshPermissionStatus(),
      _refreshStats(),
      _refreshOfflineRegions(),
    ]);
  }

  Future<void> _refreshPermissionStatus() async {
    try {
      final status =
          await ref.read(permissionsHelperProvider).getLocationStatus();
      if (mounted) setState(() => _locationStatus = status);
    } catch (_) {
      // Ignore in widget tests without permission_handler channel.
    }
  }

  Future<void> _refreshStats() async {
    try {
      final stats = await ref.read(pinRepositoryProvider).getStats();
      if (mounted) setState(() => _stats = stats);
    } catch (_) {}
  }

  Future<void> _refreshOfflineRegions() async {
    try {
      final regions = await ml.getListOfRegions();
      if (mounted) {
        setState(() {
          _offlineRegions = regions;
          _offlineStatusMessage = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _offlineStatusMessage =
              'Offline map regions available on Android & iOS builds.';
        });
      }
    }
  }

  Future<void> _exportJson({required bool geoJson}) async {
    final svc = ref.read(exportImportServiceProvider);
    final content =
        geoJson ? await svc.exportGeoJson() : await svc.exportJson();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(geoJson ? 'Export GeoJSON' : 'Export JSON'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              content,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: content));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Copied export to clipboard')),
                );
              }
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy'),
          ),
          FilledButton.icon(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final file = await svc.saveExportFile(
                content,
                prefix: geoJson ? 'pinpoint_geojson' : 'pinpoint_backup',
                extension: geoJson ? 'geojson' : 'json',
              );
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
              }
              messenger.showSnackBar(
                SnackBar(content: Text('Saved to ${file.path}')),
              );
            },
            icon: const Icon(Icons.save_alt_rounded),
            label: const Text('Save File'),
          ),
        ],
      ),
    );
  }

  Future<void> _showImportDialog() async {
    var rawJson = '';
    var filePath = '';
    var strategy = ImportConflictStrategy.skipDuplicates;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Import Pins (JSON / GeoJSON)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  onChanged: (v) => filePath = v,
                  decoration: const InputDecoration(
                    labelText: 'File Path (optional)',
                    hintText: '/path/to/pinpoint_backup.json',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => rawJson = v,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Or paste JSON / GeoJSON',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ImportConflictStrategy>(
                  initialValue: strategy,
                  decoration: const InputDecoration(
                    labelText: 'Duplicate handling',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: ImportConflictStrategy.skipDuplicates,
                      child: Text('Skip duplicates'),
                    ),
                    DropdownMenuItem(
                      value: ImportConflictStrategy.overwriteExisting,
                      child: Text('Overwrite existing'),
                    ),
                    DropdownMenuItem(
                      value: ImportConflictStrategy.importAsNew,
                      child: Text('Import all as new'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => strategy = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Import'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    rawJson = rawJson.trim();
    final trimmedPath = filePath.trim();

    if (rawJson.isEmpty && trimmedPath.isNotEmpty) {
      final f = File(trimmedPath);
      if (await f.exists()) {
        rawJson = await f.readAsString();
      }
    }
    if (rawJson.isEmpty || !mounted) return;

    final res = await ref
        .read(exportImportServiceProvider)
        .importJson(rawJson, strategy: strategy);
    await _refreshStats();
    if (!mounted) return;

    final summary =
        'Imported ${res.importedPins}, Updated ${res.updatedPins}, Skipped ${res.skippedPins}'
        '${res.errors.isNotEmpty ? ' (${res.errors.length} errors)' : ''}';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(summary)),
    );
  }

  Future<void> _showAddCategoryDialog() async {
    var rawName = '';
    var selectedIcon = 'place';
    var selectedColor = CategoryVisuals.palette.first;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('New Category'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  onChanged: (v) => rawName = v,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 12),
                const Text('Icon'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: CategoryVisuals.iconMap.entries.map((entry) {
                    final selected = entry.key == selectedIcon;
                    return ChoiceChip(
                      label: Icon(entry.value, size: 18),
                      selected: selected,
                      onSelected: (_) =>
                          setDialogState(() => selectedIcon = entry.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                const Text('Color'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: CategoryVisuals.palette.map((c) {
                    final selected = c == selectedColor;
                    return GestureDetector(
                      onTap: () => setDialogState(() => selectedColor = c),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: Color(c),
                        child: selected
                            ? const Icon(
                                Icons.check,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );

    final name = rawName.trim();
    if (created == true && name.isNotEmpty) {
      await ref.read(pinRepositoryProvider).addCategory(
            Category(
              name: name,
              icon: selectedIcon,
              colorValue: selectedColor,
              isDefault: false,
            ),
          );
      await _refreshStats();
    }
  }

  Future<void> _showAddCollectionDialog() async {
    var rawName = '';
    var rawDesc = '';

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Collection'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              onChanged: (v) => rawName = v,
              decoration: const InputDecoration(labelText: 'Collection Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              onChanged: (v) => rawDesc = v,
              decoration:
                  const InputDecoration(labelText: 'Description (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    final name = rawName.trim();
    final desc = rawDesc.trim();

    if (created == true && name.isNotEmpty) {
      await ref.read(pinRepositoryProvider).addCollection(
            PinCollection(
              name: name,
              description: desc.isEmpty ? null : desc,
              createdAt: DateTime.now(),
            ),
          );
      await _refreshStats();
    }
  }

  Future<void> _downloadNearbyOfflineRegion() async {
    final pos = await ref.read(locationServiceProvider).getCurrentBest();
    final lat = pos?.latitude ?? 37.7749;
    final lng = pos?.longitude ?? -122.4194;
    final styleUrl = ref.read(mapProviderProvider).styleString;

    final definition = ml.OfflineRegionDefinition(
      bounds: ml.LatLngBounds(
        southwest: ml.LatLng(lat - 0.05, lng - 0.05),
        northeast: ml.LatLng(lat + 0.05, lng + 0.05),
      ),
      mapStyleUrl: styleUrl,
      minZoom: 10,
      maxZoom: 15,
    );

    try {
      setState(() => _downloadProgress = 0.0);
      await ml.downloadOfflineRegion(
        definition,
        metadata: {'name': 'Area around ${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)}'},
        onEvent: (status) {
          if (!mounted) return;
          if (status is ml.InProgress) {
            setState(() => _downloadProgress = status.progress / 100.0);
          } else if (status is ml.Success) {
            setState(() => _downloadProgress = null);
            _refreshOfflineRegions();
          } else if (status is ml.Error) {
            setState(() {
              _downloadProgress = null;
              _offlineStatusMessage = status.cause.message;
            });
          }
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _downloadProgress = null;
          _offlineStatusMessage =
              'Offline tile download requires Android or iOS runtime.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final categories = ref.watch(categoriesStreamProvider).valueOrNull ?? [];
    final collections = ref.watch(collectionsStreamProvider).valueOrNull ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Appearance', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.brightness_auto_rounded),
                    label: Text('System'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode_rounded),
                    label: Text('Light'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode_rounded),
                    label: Text('Dark'),
                  ),
                ],
                selected: {themeMode},
                onSelectionChanged: (selection) {
                  ref
                      .read(themeModeProvider.notifier)
                      .setThemeMode(selection.first);
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Permissions', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('Location Permission'),
                  subtitle: Text(
                    _locationStatus != null
                        ? 'Status: ${_locationStatus!.name}'
                        : 'Tap to check or request location access',
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      await ref
                          .read(permissionsHelperProvider)
                          .ensureLocation();
                      await _refreshPermissionStatus();
                    },
                    child: const Text('Request'),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.settings_applications_outlined),
                  title: const Text('Open App Settings'),
                  onTap: () =>
                      ref.read(permissionsHelperProvider).openSettings(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Categories (${categories.length})',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              TextButton.icon(
                onPressed: _showAddCategoryDialog,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          Card(
            child: Column(
              children: categories.map((cat) {
                final color = CategoryVisuals.colorFor(cat.colorValue, context);
                return ListTile(
                  dense: true,
                  leading: Icon(
                    CategoryVisuals.iconFor(cat.icon),
                    color: color,
                  ),
                  title: Text(cat.name),
                  trailing: cat.isDefault
                      ? const Text('Default', style: TextStyle(fontSize: 12))
                      : IconButton(
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () async {
                            if (cat.id != null) {
                              await ref
                                  .read(pinRepositoryProvider)
                                  .deleteCategory(cat.id!);
                              await _refreshStats();
                            }
                          },
                        ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Collections (${collections.length})',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              TextButton.icon(
                onPressed: _showAddCollectionDialog,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          Card(
            child: collections.isEmpty
                ? const ListTile(
                    title: Text('No collections yet'),
                    subtitle: Text(
                      'Group pins into trips, hikes, or projects.',
                    ),
                  )
                : Column(
                    children: collections
                        .map(
                          (col) => ListTile(
                            dense: true,
                            leading:
                                const Icon(Icons.collections_bookmark_rounded),
                            title: Text(col.name),
                            subtitle: col.description != null
                                ? Text(col.description!)
                                : null,
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () async {
                                if (col.id != null) {
                                  await ref
                                      .read(pinRepositoryProvider)
                                      .deleteCollection(col.id!);
                                  await _refreshStats();
                                }
                              },
                            ),
                          ),
                        )
                        .toList(),
                  ),
          ),
          const SizedBox(height: 16),
          Text('Backup & Data', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.download_rounded),
                  title: const Text('Export Pins (JSON)'),
                  subtitle: const Text('Full backup with categories & collections'),
                  onTap: () => _exportJson(geoJson: false),
                ),
                ListTile(
                  leading: const Icon(Icons.public_rounded),
                  title: const Text('Export Pins (GeoJSON)'),
                  subtitle: const Text('Standard FeatureCollection for GIS tools'),
                  onTap: () => _exportJson(geoJson: true),
                ),
                ListTile(
                  leading: const Icon(Icons.upload_file_rounded),
                  title: const Text('Import Pins'),
                  subtitle: const Text('Restore from JSON or GeoJSON'),
                  onTap: _showImportDialog,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Offline Maps', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                if (_downloadProgress != null)
                  LinearProgressIndicator(value: _downloadProgress),
                ListTile(
                  leading: const Icon(Icons.offline_pin_outlined),
                  title: const Text('Download Nearby Map Area'),
                  subtitle: Text(
                    _offlineStatusMessage ??
                        '${_offlineRegions.length} cached offline region(s)',
                  ),
                  trailing: TextButton(
                    onPressed: _downloadProgress != null
                        ? null
                        : _downloadNearbyOfflineRegion,
                    child: const Text('Download'),
                  ),
                ),
                ..._offlineRegions.map(
                  (region) => ListTile(
                    dense: true,
                    title: Text(
                      (region.metadata['name'] as String?) ??
                          'Region #${region.id}',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        await ml.deleteOfflineRegion(region.id);
                        await _refreshOfflineRegions();
                      },
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.cleaning_services_outlined),
                  title: const Text('Clear Ambient Tile Cache'),
                  onTap: () async {
                    try {
                      await ml.clearAmbientCache();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Cleared ambient map tile cache'),
                          ),
                        );
                      }
                    } catch (_) {}
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Privacy & About', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                if (_stats != null)
                  ListTile(
                    leading: const Icon(Icons.storage_rounded),
                    title: const Text('Local Storage'),
                    subtitle: Text(
                      '${_stats!.activePins} active · ${_stats!.archivedPins} archived · ${_stats!.photosCount} photos',
                    ),
                  ),
                const ListTile(
                  leading: Icon(Icons.lock_outline_rounded),
                  title: Text('Privacy'),
                  subtitle: Text(
                    'Private by default. Zero analytics. All pins stay on your device.',
                  ),
                ),
                const ListTile(
                  leading: Icon(Icons.info_outline_rounded),
                  title: Text('PinPoint'),
                  subtitle: Text('v0.1.0 · Offline-first GPS bookmarks'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
