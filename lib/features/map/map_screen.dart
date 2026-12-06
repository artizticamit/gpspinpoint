import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../core/category_visuals.dart';
import '../../maps/cluster_provider.dart';
import '../../models/category.dart';
import '../../models/pin.dart';
import '../../providers.dart';
import '../../utils/geo_utils.dart';
import '../../widgets/accuracy_chip.dart';
import '../../widgets/pin_form_sheet.dart';

class MapScreen extends ConsumerStatefulWidget {
  final int? focusPinId;

  const MapScreen({super.key, this.focusPinId});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  ml.MapLibreMapController? _mapController;
  bool _styleLoaded = false;
  double _currentZoom = 3.0;
  String _searchQuery = '';
  int? _selectedCategoryId;
  bool _savingQuickPin = false;
  bool _isSyncingMarkers = false;
  bool _pendingResync = false;
  String? _lastRenderSignature;
  int? _lastFocusedPinId;
  final TextEditingController _searchController = TextEditingController();
  final Map<String, PinCluster> _circleClusterMap = {};

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusPinId != oldWidget.focusPinId && _styleLoaded) {
      final allActivePins =
          ref.read(pinsStreamProvider).valueOrNull ?? const <Pin>[];
      _focusOnPinIfRequested(allActivePins);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Pin> _filterPins(List<Pin> pins) {
    return pins.where((pin) {
      if (_selectedCategoryId != null && pin.categoryId != _selectedCategoryId) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final matchesTitle = (pin.title ?? '').toLowerCase().contains(q);
        final matchesDesc = (pin.description ?? '').toLowerCase().contains(q);
        final matchesCoords =
            '${pin.latitude},${pin.longitude}'.toLowerCase().contains(q);
        return matchesTitle || matchesDesc || matchesCoords;
      }
      return true;
    }).toList();
  }

  Future<void> _syncMarkersFromState({bool force = false}) async {
    if (!mounted) return;
    final controller = _mapController;
    if (controller == null || !_styleLoaded || controller.isDisposed) return;

    if (_isSyncingMarkers) {
      _pendingResync = true;
      return;
    }

    _isSyncingMarkers = true;
    try {
      final allActivePins =
          ref.read(pinsStreamProvider).valueOrNull ?? const <Pin>[];
      final categories =
          ref.read(categoriesStreamProvider).valueOrNull ?? const <Category>[];
      final categoryById = <int, Category>{
        for (final c in categories)
          if (c.id != null) c.id!: c,
      };
      final pins = _filterPins(allActivePins);

      final zoom = controller.cameraPosition?.zoom ?? _currentZoom;
      final clusterProvider = ref.read(clusterProviderProvider);
      final clusters = clusterProvider.clusterPins(pins, zoom: zoom);

      final optionsList = <ml.CircleOptions>[];
      final sigBuffer = StringBuffer();
      for (final cluster in clusters) {
        final String fillHex;
        if (!cluster.isCluster) {
          final catId = cluster.primaryPin.categoryId;
          final cat = catId != null ? categoryById[catId] : null;
          fillHex = CategoryVisuals.hexColorFor(cat?.colorValue);
        } else {
          fillHex = '#D97706';
        }
        final radius = cluster.isCluster ? 14.0 : 9.0;
        sigBuffer.write(
          '${cluster.centerLatitude.toStringAsFixed(6)},'
          '${cluster.centerLongitude.toStringAsFixed(6)},'
          '${cluster.count},$fillHex,$radius;',
        );
        optionsList.add(
          ml.CircleOptions(
            geometry: ml.LatLng(
              cluster.centerLatitude,
              cluster.centerLongitude,
            ),
            circleRadius: radius,
            circleColor: fillHex,
            circleStrokeWidth: 2.5,
            circleStrokeColor: '#FFFFFF',
            circleOpacity: 0.92,
          ),
        );
      }

      final signature = sigBuffer.toString();
      if (!force && signature == _lastRenderSignature) {
        return;
      }

      await controller.clearCircles();
      _circleClusterMap.clear();

      if (optionsList.isNotEmpty) {
        final added = await controller.addCircles(optionsList);
        for (var i = 0; i < added.length && i < clusters.length; i++) {
          _circleClusterMap[added[i].id] = clusters[i];
        }
      }
      _lastRenderSignature = signature;
    } catch (_) {
      // Ignore transient platform channel errors if map is tearing down.
    } finally {
      _isSyncingMarkers = false;
      if (_pendingResync) {
        _pendingResync = false;
        scheduleMicrotask(() => _syncMarkersFromState());
      }
    }
  }

  void _handleStyleLoaded() {
    if (!mounted) return;
    setState(() {
      _styleLoaded = true;
      _lastRenderSignature = null;
    });
    _syncMarkersFromState(force: true);
    final allActivePins =
        ref.read(pinsStreamProvider).valueOrNull ?? const <Pin>[];
    _focusOnPinIfRequested(allActivePins);
  }

  void _handleCameraIdle() {
    if (!mounted) return;
    final z = _mapController?.cameraPosition?.zoom;
    if (z != null && (z - _currentZoom).abs() >= 0.5) {
      _currentZoom = z;
      _syncMarkersFromState();
    }
  }

  void _onCircleTapped(ml.Circle circle) {
    final cluster = _circleClusterMap[circle.id];
    if (cluster == null) return;

    if (cluster.isCluster) {
      final controller = _mapController;
      if (controller != null && !controller.isDisposed) {
        final nextZoom = ((controller.cameraPosition?.zoom ?? _currentZoom) + 2)
            .clamp(2.0, 18.0);
        controller.animateCamera(
          ml.CameraUpdate.newLatLngZoom(
            ml.LatLng(cluster.centerLatitude, cluster.centerLongitude),
            nextZoom,
          ),
        );
      }
      return;
    }

    _showPinPreview(cluster.primaryPin);
  }

  void _showPinPreview(Pin pin) {
    final categories = ref.read(categoriesStreamProvider).valueOrNull ?? [];
    Category? cat;
    for (final c in categories) {
      if (c.id == pin.categoryId) {
        cat = c;
        break;
      }
    }
    final locSvc = ref.read(locationServiceProvider);
    final currentPos = ref.read(currentPositionProvider);
    final distance = currentPos != null
        ? GeoUtils.formatDistance(
            GeoUtils.distanceMeters(
              currentPos.latitude,
              currentPos.longitude,
              pin.latitude,
              pin.longitude,
            ),
          )
        : null;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: CategoryVisuals.colorFor(
                      cat?.colorValue,
                      ctx,
                    ).withValues(alpha: 0.15),
                    child: Icon(
                      CategoryVisuals.iconFor(cat?.icon),
                      color: CategoryVisuals.colorFor(cat?.colorValue, ctx),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pin.displayTitle,
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                        Text(
                          [
                            if (cat != null) cat.name,
                            GeoUtils.formatCoordinates(
                              pin.latitude,
                              pin.longitude,
                            ),
                            if (distance != null) distance,
                          ].join(' · '),
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  AccuracyChip(
                    accuracyLabel: locSvc.formatAccuracy(pin.accuracy),
                    level: locSvc.labelFromAccuracy(pin.accuracy),
                  ),
                ],
              ),
              if (pin.description != null && pin.description!.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(pin.description!),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        if (pin.id != null) {
                          context.push('/pin/${pin.id}');
                        }
                      },
                      icon: const Icon(Icons.info_outline_rounded),
                      label: const Text('Details'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await ref
                            .read(navigationLauncherProvider)
                            .openExternalMap(
                              pin.latitude,
                              pin.longitude,
                              label: pin.displayTitle,
                            );
                      },
                      icon: const Icon(Icons.navigation_rounded),
                      label: const Text('Navigate'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _centerOnUser() async {
    final pos = await ref.read(locationServiceProvider).getCurrentBest();
    if (!mounted) return;
    if (pos == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to get GPS location. Check permissions.'),
        ),
      );
      return;
    }
    ref.read(currentPositionProvider.notifier).state = pos;
    await _mapController?.animateCamera(
      ml.CameraUpdate.newLatLngZoom(
        ml.LatLng(pos.latitude, pos.longitude),
        15.0,
      ),
    );
  }

  Future<void> _quickPinOnMap() async {
    if (_savingQuickPin) return;
    setState(() => _savingQuickPin = true);
    try {
      final pos = await ref.read(locationServiceProvider).getCurrentBest();
      if (!mounted) return;

      if (pos == null) {
        final target = _mapController?.cameraPosition?.target;
        final created = await showPinFormSheet(
          context,
          initialLatitude: target?.latitude ?? 0.0,
          initialLongitude: target?.longitude ?? 0.0,
          initialAccuracy: 0.0,
        );
        if (created != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved "${created.displayTitle}"')),
          );
        }
        return;
      }

      ref.read(currentPositionProvider.notifier).state = pos;
      final now = DateTime.now();
      final pin = Pin(
        latitude: pos.latitude,
        longitude: pos.longitude,
        altitude: pos.altitude,
        accuracy: pos.accuracy,
        createdAt: now,
        updatedAt: now,
      );
      final id = await ref.read(pinRepositoryProvider).addPin(pin);
      await _mapController?.animateCamera(
        ml.CameraUpdate.newLatLngZoom(
          ml.LatLng(pos.latitude, pos.longitude),
          16.0,
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Pin #$id saved at current location'),
            action: SnackBarAction(
              label: 'Details',
              onPressed: () => context.push('/pin/$id'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingQuickPin = false);
    }
  }

  void _focusOnPinIfRequested(List<Pin> pins) {
    final targetId = widget.focusPinId;
    if (targetId == null || targetId == _lastFocusedPinId || !_styleLoaded) {
      return;
    }
    for (final p in pins) {
      if (p.id == targetId) {
        _lastFocusedPinId = targetId;
        _mapController?.animateCamera(
          ml.CameraUpdate.newLatLngZoom(
            ml.LatLng(p.latitude, p.longitude),
            16.0,
          ),
        );
        break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mapProvider = ref.read(mapProviderProvider);
    final pinsAsync = ref.watch(pinsStreamProvider);
    final categories = ref.watch(categoriesStreamProvider).valueOrNull ?? [];

    final allActivePins = pinsAsync.valueOrNull ?? const <Pin>[];
    final filteredPins = _filterPins(allActivePins);

    if (_styleLoaded) {
      scheduleMicrotask(() {
        _syncMarkersFromState();
        _focusOnPinIfRequested(allActivePins);
      });
    }

    final initialCenter = allActivePins.isNotEmpty
        ? ml.LatLng(allActivePins.first.latitude, allActivePins.first.longitude)
        : const ml.LatLng(20.0, 0.0);
    final initialZoom = allActivePins.isNotEmpty ? 11.0 : 2.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Map'),
        actions: [
          if (!mapProvider.hasCustomApiKey)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(
                label: const Text('Demo tiles'),
                visualDensity: VisualDensity.compact,
                side: BorderSide.none,
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          ml.MapLibreMap(
            styleString: mapProvider.styleString,
            trackCameraPosition: true,
            onMapCreated: (c) {
              _mapController = c;
              c.onCircleTapped.add(_onCircleTapped);
            },
            onStyleLoadedCallback: _handleStyleLoaded,
            onCameraIdle: _handleCameraIdle,
            onMapLongClick: (_, latLng) async {
              final created = await showPinFormSheet(
                context,
                initialLatitude: latLng.latitude,
                initialLongitude: latLng.longitude,
                initialAccuracy: 0.0,
              );
              if (created != null && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Dropped "${created.displayTitle}"')),
                );
              }
            },
            initialCameraPosition: ml.CameraPosition(
              target: initialCenter,
              zoom: initialZoom,
            ),
            myLocationEnabled: true,
            myLocationTrackingMode: ml.MyLocationTrackingMode.none,
          ),
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  elevation: 2,
                  borderRadius: BorderRadius.circular(14),
                  color: Theme.of(context).colorScheme.surface,
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: 'Search saved pins on map',
                      border: InputBorder.none,
                      filled: false,
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                ),
                if (_searchQuery.trim().isNotEmpty && filteredPins.isNotEmpty)
                  Card(
                    margin: const EdgeInsets.only(top: 6),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 200),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: filteredPins.length,
                        itemBuilder: (ctx, i) {
                          final p = filteredPins[i];
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.place_rounded),
                            title: Text(p.displayTitle),
                            subtitle: Text(
                              GeoUtils.formatCoordinates(
                                p.latitude,
                                p.longitude,
                              ),
                            ),
                            onTap: () {
                              FocusScope.of(context).unfocus();
                              _mapController?.animateCamera(
                                ml.CameraUpdate.newLatLngZoom(
                                  ml.LatLng(p.latitude, p.longitude),
                                  15.5,
                                ),
                              );
                              _showPinPreview(p);
                            },
                          );
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      FilterChip(
                        label: Text('All (${allActivePins.length})'),
                        selected: _selectedCategoryId == null,
                        onSelected: (_) =>
                            setState(() => _selectedCategoryId = null),
                      ),
                      ...categories.map(
                        (cat) => Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: FilterChip(
                            avatar: Icon(
                              CategoryVisuals.iconFor(cat.icon),
                              size: 16,
                              color: CategoryVisuals.colorFor(
                                cat.colorValue,
                                context,
                              ),
                            ),
                            label: Text(cat.name),
                            selected: _selectedCategoryId == cat.id,
                            onSelected: (_) => setState(() {
                              _selectedCategoryId =
                                  _selectedCategoryId == cat.id ? null : cat.id;
                            }),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 16,
            right: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FloatingActionButton.small(
                  heroTag: 'map_recenter_fab',
                  tooltip: 'Center on my GPS location',
                  onPressed: _centerOnUser,
                  child: const Icon(Icons.my_location_rounded),
                ),
                const SizedBox(height: 12),
                FloatingActionButton.extended(
                  heroTag: 'map_quick_pin_fab',
                  onPressed: _savingQuickPin ? null : _quickPinOnMap,
                  icon: _savingQuickPin
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_location_alt_rounded),
                  label: const Text('Quick Pin'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
