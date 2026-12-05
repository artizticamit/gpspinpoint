import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import '../../core/category_visuals.dart';
import '../../models/category.dart';
import '../../models/collection.dart';
import '../../models/pin.dart';
import '../../providers.dart';
import '../../utils/geo_utils.dart';
import '../../widgets/accuracy_chip.dart';
import '../../widgets/pin_form_sheet.dart';

enum PinListFilter { active, nearby, archived }

enum PinSortOption { recent, name, nearest, accuracy }

class PinsListScreen extends ConsumerStatefulWidget {
  const PinsListScreen({super.key});

  @override
  ConsumerState<PinsListScreen> createState() => _PinsListScreenState();
}

class _PinsListScreenState extends ConsumerState<PinsListScreen> {
  String _query = '';
  PinListFilter _filter = PinListFilter.active;
  PinSortOption _sort = PinSortOption.recent;
  int? _selectedCategoryId;
  int? _selectedCollectionId;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _activateNearbyMode() async {
    setState(() {
      _filter = PinListFilter.nearby;
      _sort = PinSortOption.nearest;
    });
    if (ref.read(currentPositionProvider) == null) {
      final pos = await ref.read(locationServiceProvider).getCurrentBest();
      if (pos != null && mounted) {
        ref.read(currentPositionProvider.notifier).state = pos;
      }
    }
  }

  List<Pin> _applyFiltersAndSort(
    List<Pin> allPins,
    Position? currentPos,
  ) {
    final q = _query.trim().toLowerCase();
    final filtered = allPins.where((p) {
      if (_filter == PinListFilter.archived) {
        if (!p.isArchived) return false;
      } else {
        if (p.isArchived) return false;
      }

      if (_filter == PinListFilter.nearby && currentPos != null) {
        final dist = GeoUtils.distanceMeters(
          currentPos.latitude,
          currentPos.longitude,
          p.latitude,
          p.longitude,
        );
        if (dist > 10000) return false; // 10 km radius
      }

      if (_selectedCategoryId != null && p.categoryId != _selectedCategoryId) {
        return false;
      }

      if (_selectedCollectionId != null &&
          p.collectionId != _selectedCollectionId) {
        return false;
      }

      if (q.isNotEmpty) {
        final titleMatch = (p.title ?? '').toLowerCase().contains(q);
        final descMatch = (p.description ?? '').toLowerCase().contains(q);
        final coordMatch =
            '${p.latitude}, ${p.longitude}'.toLowerCase().contains(q);
        if (!titleMatch && !descMatch && !coordMatch) return false;
      }
      return true;
    }).toList();

    switch (_sort) {
      case PinSortOption.recent:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case PinSortOption.name:
        filtered.sort(
          (a, b) => a.displayTitle
              .toLowerCase()
              .compareTo(b.displayTitle.toLowerCase()),
        );
      case PinSortOption.nearest:
        if (currentPos != null) {
          filtered.sort((a, b) {
            final da = GeoUtils.distanceMeters(
              currentPos.latitude,
              currentPos.longitude,
              a.latitude,
              a.longitude,
            );
            final db = GeoUtils.distanceMeters(
              currentPos.latitude,
              currentPos.longitude,
              b.latitude,
              b.longitude,
            );
            return da.compareTo(db);
          });
        }
      case PinSortOption.accuracy:
        filtered.sort((a, b) => a.accuracy.compareTo(b.accuracy));
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final pinsAsync = ref.watch(allPinsStreamProvider);
    final categories = ref.watch(categoriesStreamProvider).valueOrNull ?? [];
    final collections = ref.watch(collectionsStreamProvider).valueOrNull ?? [];
    final currentPos = ref.watch(currentPositionProvider);
    final locSvc = ref.read(locationServiceProvider);

    final categoryById = <int, Category>{
      for (final c in categories)
        if (c.id != null) c.id!: c,
    };
    final collectionById = <int, PinCollection>{
      for (final c in collections)
        if (c.id != null) c.id!: c,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pins'),
        actions: [
          PopupMenuButton<PinSortOption>(
            tooltip: 'Sort pins',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (opt) => setState(() => _sort = opt),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: PinSortOption.recent,
                child: Text('Sort: Most Recent'),
              ),
              PopupMenuItem(
                value: PinSortOption.name,
                child: Text('Sort: Name (A-Z)'),
              ),
              PopupMenuItem(
                value: PinSortOption.nearest,
                child: Text('Sort: Nearest'),
              ),
              PopupMenuItem(
                value: PinSortOption.accuracy,
                child: Text('Sort: Best Accuracy'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'pins_add_fab',
        tooltip: 'Add Pin',
        onPressed: () async {
          final created = await showPinFormSheet(
            context,
            initialLatitude: currentPos?.latitude ?? 0.0,
            initialLongitude: currentPos?.longitude ?? 0.0,
            initialAccuracy: currentPos?.accuracy ?? 0.0,
            initialAltitude: currentPos?.altitude,
          );
          if (created != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Added "${created.displayTitle}"')),
            );
          }
        },
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'Search title, notes, or coordinates',
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      )
                    : null,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Active'),
                  selected: _filter == PinListFilter.active,
                  onSelected: (_) =>
                      setState(() => _filter = PinListFilter.active),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('Nearby'),
                  selected: _filter == PinListFilter.nearby,
                  onSelected: (_) => _activateNearbyMode(),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('Archived'),
                  selected: _filter == PinListFilter.archived,
                  onSelected: (_) =>
                      setState(() => _filter = PinListFilter.archived),
                ),
                const Spacer(),
                if (collections.isNotEmpty)
                  DropdownButton<int?>(
                    value: collections.any((c) => c.id == _selectedCollectionId)
                        ? _selectedCollectionId
                        : null,
                    hint: const Text('Collection'),
                    underline: const SizedBox.shrink(),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('All collections'),
                      ),
                      ...collections.map(
                        (c) => DropdownMenuItem<int?>(
                          value: c.id,
                          child: Text(c.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _selectedCollectionId = v),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                FilterChip(
                  label: const Text('All Categories'),
                  selected: _selectedCategoryId == null,
                  onSelected: (_) => setState(() => _selectedCategoryId = null),
                ),
                ...categories.map(
                  (cat) => Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: FilterChip(
                      avatar: Icon(
                        CategoryVisuals.iconFor(cat.icon),
                        size: 16,
                        color: CategoryVisuals.colorFor(cat.colorValue, context),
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
          const SizedBox(height: 4),
          Expanded(
            child: pinsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error loading pins: $err')),
              data: (allPins) {
                final list = _applyFiltersAndSort(allPins, currentPos);
                if (list.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _filter == PinListFilter.nearby && currentPos == null
                            ? 'No GPS fix yet for Nearby filter. Refresh GPS on Home or Map.'
                            : 'No matching pins found.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 80),
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final p = list[i];
                    final cat =
                        p.categoryId != null ? categoryById[p.categoryId!] : null;
                    final col = p.collectionId != null
                        ? collectionById[p.collectionId!]
                        : null;
                    final catColor =
                        CategoryVisuals.colorFor(cat?.colorValue, context);
                    final distStr = currentPos != null
                        ? GeoUtils.formatDistance(
                            GeoUtils.distanceMeters(
                              currentPos.latitude,
                              currentPos.longitude,
                              p.latitude,
                              p.longitude,
                            ),
                          )
                        : null;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: catColor.withValues(alpha: 0.15),
                          child: Icon(
                            CategoryVisuals.iconFor(cat?.icon),
                            color: catColor,
                          ),
                        ),
                        title: Text(p.displayTitle),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              [
                                GeoUtils.formatCoordinates(
                                  p.latitude,
                                  p.longitude,
                                  decimals: 4,
                                ),
                                if (distStr != null) distStr,
                                if (cat != null) cat.name,
                                if (col != null) col.name,
                              ].join(' · '),
                            ),
                            if (p.description != null &&
                                p.description!.trim().isNotEmpty)
                              Text(
                                p.description!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AccuracyChip(
                              accuracyLabel: '±${p.accuracy.round()}m',
                              level: locSvc.labelFromAccuracy(p.accuracy),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (action) async {
                                final repo = ref.read(pinRepositoryProvider);
                                if (action == 'edit') {
                                  await showPinFormSheet(context, initialPin: p);
                                } else if (action == 'map' && p.id != null) {
                                  context.go('/map?pinId=${p.id}');
                                } else if (action == 'archive' && p.id != null) {
                                  await repo.setArchived(p.id!, !p.isArchived);
                                } else if (action == 'delete' && p.id != null) {
                                  await repo.delete(p.id!);
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'map',
                                  child: Text('Show on Map'),
                                ),
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit'),
                                ),
                                PopupMenuItem(
                                  value: 'archive',
                                  child: Text(
                                    p.isArchived ? 'Unarchive' : 'Archive',
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        onTap: () {
                          if (p.id != null) context.push('/pin/${p.id}');
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
