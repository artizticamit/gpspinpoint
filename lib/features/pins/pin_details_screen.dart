import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as path;

import '../../core/category_visuals.dart';
import '../../models/category.dart';
import '../../models/collection.dart';
import '../../models/pin.dart';
import '../../models/pin_photo.dart';
import '../../providers.dart';
import '../../services/navigation_launcher_service.dart';
import '../../utils/geo_utils.dart';
import '../../widgets/accuracy_chip.dart';
import '../../widgets/pin_form_sheet.dart';

class PinDetailsScreen extends ConsumerWidget {
  final int? pinId;

  const PinDetailsScreen({super.key, required this.pinId});

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Pin pin,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Pin?'),
        content: Text('Delete "${pin.displayTitle}" permanently?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && pin.id != null) {
      await ref.read(pinRepositoryProvider).delete(pin.id!);
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _showNavigationOptions(
    BuildContext context,
    WidgetRef ref,
    Pin pin,
  ) async {
    final launcher = ref.read(navigationLauncherProvider);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.navigation_rounded),
              title: const Text('Default Maps App'),
              subtitle: const Text('Opens native geo: handler'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await launcher.openExternalMap(
                  pin.latitude,
                  pin.longitude,
                  label: pin.displayTitle,
                  app: ExternalMapApp.systemDefault,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.map_rounded),
              title: const Text('Google Maps'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await launcher.openExternalMap(
                  pin.latitude,
                  pin.longitude,
                  label: pin.displayTitle,
                  app: ExternalMapApp.googleMaps,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.explore_rounded),
              title: const Text('Apple Maps'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await launcher.openExternalMap(
                  pin.latitude,
                  pin.longitude,
                  label: pin.displayTitle,
                  app: ExternalMapApp.appleMaps,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.public_rounded),
              title: const Text('OpenStreetMap'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await launcher.openExternalMap(
                  pin.latitude,
                  pin.longitude,
                  label: pin.displayTitle,
                  app: ExternalMapApp.openStreetMap,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddPhotoDialog(
    BuildContext context,
    WidgetRef ref,
    Pin pin,
  ) async {
    var rawPath = '';
    var rawCaption = '';
    var copyToAppDir = true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Attach Local Photo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                onChanged: (v) => rawPath = v,
                decoration: const InputDecoration(
                  labelText: 'Local Image Path',
                  hintText: '/path/to/photo.jpg',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                onChanged: (v) => rawCaption = v,
                decoration: const InputDecoration(
                  labelText: 'Caption (optional)',
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: copyToAppDir,
                onChanged: (v) => setState(() => copyToAppDir = v ?? true),
                title: const Text('Copy into PinPoint storage'),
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
              child: const Text('Attach'),
            ),
          ],
        ),
      ),
    );

    if (saved != true || pin.id == null) return;

    rawPath = rawPath.trim();
    final caption = rawCaption.trim();

    if (rawPath.isEmpty) return;

    var storedPath = rawPath;
    if (copyToAppDir) {
      final file = File(rawPath);
      if (await file.exists()) {
        final filename =
            'pin_${pin.id}_${DateTime.now().millisecondsSinceEpoch}${path.extension(rawPath)}';
        storedPath =
            await ref.read(photosServiceProvider).savePhoto(file, filename);
      }
    }

    await ref.read(pinRepositoryProvider).addPhoto(
          PinPhoto(
            pinId: pin.id!,
            filePath: storedPath,
            caption: caption.isEmpty ? null : caption,
            createdAt: DateTime.now(),
          ),
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (pinId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Pin Details')),
        body: const Center(child: Text('Pin not found')),
      );
    }

    final pinAsync = ref.watch(pinByIdStreamProvider(pinId!));
    final photosAsync = ref.watch(pinPhotosStreamProvider(pinId!));
    final categories = ref.watch(categoriesStreamProvider).valueOrNull ?? [];
    final collections = ref.watch(collectionsStreamProvider).valueOrNull ?? [];
    final locSvc = ref.read(locationServiceProvider);
    final dateFmt = DateFormat.yMMMd().add_jm();

    return pinAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Pin Details')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Pin Details')),
        body: Center(child: Text('Failed to load pin: $err')),
      ),
      data: (pin) {
        if (pin == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Pin Details')),
            body: const Center(child: Text('Pin not found')),
          );
        }

        Category? category;
        for (final c in categories) {
          if (c.id == pin.categoryId) {
            category = c;
            break;
          }
        }
        PinCollection? collection;
        for (final c in collections) {
          if (c.id == pin.collectionId) {
            collection = c;
            break;
          }
        }

        final coordsStr =
            GeoUtils.formatCoordinates(pin.latitude, pin.longitude, decimals: 6);
        final photos = photosAsync.valueOrNull ?? const <PinPhoto>[];

        return Scaffold(
          appBar: AppBar(
            title: const Text('Pin Details'),
            actions: [
              IconButton(
                tooltip: 'Edit Pin',
                onPressed: () => showPinFormSheet(context, initialPin: pin),
                icon: const Icon(Icons.edit_rounded),
              ),
              IconButton(
                tooltip: 'Copy Shareable Location',
                onPressed: () async {
                  final mapUrl = GeoUtils.buildGoogleMapsUrl(
                    pin.latitude,
                    pin.longitude,
                    label: pin.displayTitle,
                  );
                  final shareText = '${pin.displayTitle}\n$coordsStr\n$mapUrl';
                  await Clipboard.setData(ClipboardData(text: shareText));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Shareable location copied to clipboard'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.share_rounded),
              ),
              IconButton(
                tooltip: 'Delete Pin',
                onPressed: () => _confirmDelete(context, ref, pin),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      pin.displayTitle,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  AccuracyChip(
                    accuracyLabel: locSvc.formatAccuracy(pin.accuracy),
                    level: locSvc.labelFromAccuracy(pin.accuracy),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (category != null)
                    Chip(
                      avatar: Icon(
                        CategoryVisuals.iconFor(category.icon),
                        size: 16,
                        color: CategoryVisuals.colorFor(
                          category.colorValue,
                          context,
                        ),
                      ),
                      label: Text(category.name),
                    ),
                  if (collection != null)
                    Chip(
                      avatar: const Icon(
                        Icons.collections_bookmark_rounded,
                        size: 16,
                      ),
                      label: Text(collection.name),
                    ),
                  if (pin.isArchived)
                    const Chip(
                      avatar: Icon(Icons.archive_outlined, size: 16),
                      label: Text('Archived'),
                    ),
                ],
              ),
              if (pin.description != null && pin.description!.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(pin.description!),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.location_on_outlined),
                      title: const Text('Coordinates'),
                      subtitle: Text(coordsStr),
                      trailing: IconButton(
                        tooltip: 'Copy coordinates',
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: coordsStr));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Coordinates copied'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy_rounded),
                      ),
                    ),
                    if (pin.altitude != null)
                      ListTile(
                        leading: const Icon(Icons.terrain_rounded),
                        title: const Text('Altitude'),
                        subtitle: Text('${pin.altitude!.toStringAsFixed(1)} m'),
                      ),
                    ListTile(
                      leading: const Icon(Icons.schedule_rounded),
                      title: const Text('Created'),
                      subtitle: Text(dateFmt.format(pin.createdAt)),
                    ),
                    ListTile(
                      leading: const Icon(Icons.update_rounded),
                      title: const Text('Last Updated'),
                      subtitle: Text(dateFmt.format(pin.updatedAt)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        if (pin.id != null) {
                          context.go('/map?pinId=${pin.id}');
                        }
                      },
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Show on Map'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () =>
                          _showNavigationOptions(context, ref, pin),
                      icon: const Icon(Icons.navigation_rounded),
                      label: const Text('Navigate'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Photos (${photos.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  TextButton.icon(
                    onPressed: () => _showAddPhotoDialog(context, ref, pin),
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: const Text('Attach Photo'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (photos.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No local photos attached to this pin yet.'),
                  ),
                )
              else
                ...photos.map(
                  (photo) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: _PhotoThumb(filePath: photo.filePath),
                      title: Text(
                        photo.caption?.isNotEmpty == true
                            ? photo.caption!
                            : path.basename(photo.filePath),
                      ),
                      subtitle: Text(
                        photo.filePath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove photo',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () async {
                          if (photo.id != null) {
                            await ref
                                .read(pinRepositoryProvider)
                                .deletePhoto(photo.id!);
                          }
                        },
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PhotoThumb extends StatelessWidget {
  final String filePath;
  const _PhotoThumb({required this.filePath});

  @override
  Widget build(BuildContext context) {
    final file = File(filePath);
    if (file.existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          file,
          width: 48,
          height: 48,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.photo_outlined),
    );
  }
}
