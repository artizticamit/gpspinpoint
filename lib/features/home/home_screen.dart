import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/category_visuals.dart';
import '../../models/category.dart';
import '../../models/pin.dart';
import '../../providers.dart';
import '../../utils/geo_utils.dart';
import '../../widgets/accuracy_chip.dart';
import '../../widgets/pin_form_sheet.dart';
import '../../widgets/primary_button.dart';
import 'home_controller.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(homeControllerProvider.notifier);
    final state = ref.watch(homeControllerProvider);
    final categories = ref.watch(categoriesStreamProvider).valueOrNull ?? [];
    final collections = ref.watch(collectionsStreamProvider).valueOrNull ?? [];
    final categoryById = <int, Category>{
      for (final c in categories)
        if (c.id != null) c.id!: c,
    };
    final dateFmt = DateFormat.MMMd().add_jm();

    return Scaffold(
      appBar: AppBar(
        title: const Text('PinPoint'),
        actions: [
          IconButton(
            tooltip: 'Refresh GPS fix',
            onPressed: state.isAcquiringFix ? null : controller.refreshLocation,
            icon: const Icon(Icons.my_location_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await controller.loadRecent();
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'GPS Status',
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                state.statusText,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (state.lastPosition != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  GeoUtils.formatCoordinates(
                                    state.lastPosition!.latitude,
                                    state.lastPosition!.longitude,
                                  ),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ],
                          ),
                        ),
                        AccuracyChip(
                          accuracyLabel: state.accuracyLabel,
                          level: state.accuracyLevel,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: 'Save Location',
                      icon: Icons.add_location_alt_rounded,
                      isLoading: state.isAcquiringFix,
                      onPressed: () async {
                        final savedId = await controller.quickPin();
                        if (!context.mounted) return;
                        final messenger = ScaffoldMessenger.of(context);
                        if (savedId != null) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('Pin #$savedId saved'),
                              action: SnackBarAction(
                                label: 'Details',
                                onPressed: () {
                                  context.push('/pin/$savedId');
                                },
                              ),
                            ),
                          );
                        } else {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not get GPS fix. Check location permissions.',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final pos = state.lastPosition;
                        final created = await showPinFormSheet(
                          context,
                          initialLatitude: pos?.latitude,
                          initialLongitude: pos?.longitude,
                          initialAccuracy: pos?.accuracy,
                          initialAltitude: pos?.altitude,
                        );
                        if (created != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content:
                                  Text('Saved "${created.displayTitle}"'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.edit_location_alt_outlined),
                      label: const Text('Save with Details / Coordinates'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _StatCard(
                  icon: Icons.place_rounded,
                  label: 'Recent Pins',
                  value: '${state.recent.length}',
                ),
                const SizedBox(width: 8),
                _StatCard(
                  icon: Icons.category_rounded,
                  label: 'Categories',
                  value: '${categories.length}',
                ),
                const SizedBox(width: 8),
                _StatCard(
                  icon: Icons.collections_bookmark_rounded,
                  label: 'Collections',
                  value: '${collections.length}',
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Pins',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                TextButton(
                  onPressed: () => context.go('/pins'),
                  child: const Text('View all'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (state.recent.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(
                        Icons.explore_outlined,
                        size: 40,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'No pins saved yet',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Tap "Save Location" to bookmark your current GPS coordinates offline.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              ...state.recent.map(
                (p) => _RecentPinTile(
                  pin: p,
                  category: p.categoryId != null
                      ? categoryById[p.categoryId!]
                      : null,
                  lastPosition: state.lastPosition,
                  formattedDate: dateFmt.format(p.createdAt),
                  onTap: () => context.push('/pin/${p.id}'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          child: Column(
            children: [
              Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 4),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentPinTile extends StatelessWidget {
  final Pin pin;
  final Category? category;
  final dynamic lastPosition;
  final String formattedDate;
  final VoidCallback onTap;

  const _RecentPinTile({
    required this.pin,
    required this.category,
    required this.lastPosition,
    required this.formattedDate,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final catColor = CategoryVisuals.colorFor(category?.colorValue, context);
    String? distanceText;
    if (lastPosition != null) {
      final meters = GeoUtils.distanceMeters(
        lastPosition.latitude as double,
        lastPosition.longitude as double,
        pin.latitude,
        pin.longitude,
      );
      distanceText = GeoUtils.formatDistance(meters);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: catColor.withValues(alpha: 0.15),
          child: Icon(
            CategoryVisuals.iconFor(category?.icon),
            color: catColor,
          ),
        ),
        title: Text(pin.displayTitle),
        subtitle: Text(
          [
            GeoUtils.formatCoordinates(pin.latitude, pin.longitude, decimals: 4),
            if (distanceText != null) distanceText,
            formattedDate,
          ].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
