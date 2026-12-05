import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../models/pin.dart' as m;
import '../../providers.dart';
import '../../services/location_service.dart';

class HomeState {
  final String statusText;
  final String accuracyLabel;
  final AccuracyLabel? accuracyLevel;
  final Position? lastPosition;
  final bool isAcquiringFix;
  final List<m.Pin> recent;

  const HomeState({
    required this.statusText,
    required this.accuracyLabel,
    this.accuracyLevel,
    this.lastPosition,
    this.isAcquiringFix = false,
    required this.recent,
  });

  HomeState copyWith({
    String? statusText,
    String? accuracyLabel,
    AccuracyLabel? accuracyLevel,
    bool clearAccuracyLevel = false,
    Position? lastPosition,
    bool? isAcquiringFix,
    List<m.Pin>? recent,
  }) =>
      HomeState(
        statusText: statusText ?? this.statusText,
        accuracyLabel: accuracyLabel ?? this.accuracyLabel,
        accuracyLevel:
            clearAccuracyLevel ? null : (accuracyLevel ?? this.accuracyLevel),
        lastPosition: lastPosition ?? this.lastPosition,
        isAcquiringFix: isAcquiringFix ?? this.isAcquiringFix,
        recent: recent ?? this.recent,
      );
}

final homeControllerProvider =
    StateNotifierProvider<HomeController, HomeState>((ref) => HomeController(ref));

class HomeController extends StateNotifier<HomeState> {
  final Ref ref;
  StreamSubscription<List<m.Pin>>? _pinsSub;

  HomeController(this.ref)
      : super(const HomeState(
          statusText: 'Ready to pin',
          accuracyLabel: 'No GPS fix yet',
          recent: [],
        )) {
    _listenRecent();
  }

  void _listenRecent() {
    final repo = ref.read(pinRepositoryProvider);
    _pinsSub = repo.watchAll(includeArchived: false).listen((pins) {
      if (mounted) {
        state = state.copyWith(recent: pins.take(20).toList());
      }
    });
    loadRecent();
  }

  Future<void> loadRecent() async {
    final repo = ref.read(pinRepositoryProvider);
    final pins = await repo.getRecent(limit: 20, includeArchived: false);
    if (mounted) {
      state = state.copyWith(recent: pins);
    }
  }

  Future<Position?> refreshLocation() async {
    if (state.isAcquiringFix) return state.lastPosition;
    state = state.copyWith(
      isAcquiringFix: true,
      statusText: 'Acquiring GPS fix...',
    );

    final locationSvc = ref.read(locationServiceProvider);
    final loc = await locationSvc.getCurrentBest();
    if (!mounted) return loc;

    if (loc == null) {
      state = state.copyWith(
        isAcquiringFix: false,
        statusText: 'Location unavailable or permission denied',
        accuracyLabel: 'Unavailable',
        clearAccuracyLevel: true,
      );
      return null;
    }

    final level = locationSvc.labelFromAccuracy(loc.accuracy);
    ref.read(currentPositionProvider.notifier).state = loc;
    state = state.copyWith(
      isAcquiringFix: false,
      lastPosition: loc,
      accuracyLevel: level,
      accuracyLabel: locationSvc.formatAccuracy(loc.accuracy),
      statusText: 'GPS fix ready',
    );
    return loc;
  }

  Future<int?> quickPin({String? title, int? categoryId}) async {
    if (state.isAcquiringFix) return null;
    state = state.copyWith(
      isAcquiringFix: true,
      statusText: 'Getting best GPS accuracy...',
    );

    final locationSvc = ref.read(locationServiceProvider);
    final loc = await locationSvc.getCurrentBest();
    if (!mounted) return null;

    if (loc == null) {
      state = state.copyWith(
        isAcquiringFix: false,
        statusText: 'Unable to acquire location',
        accuracyLabel: 'Unavailable',
        clearAccuracyLevel: true,
      );
      return null;
    }

    final level = locationSvc.labelFromAccuracy(loc.accuracy);
    ref.read(currentPositionProvider.notifier).state = loc;

    final repo = ref.read(pinRepositoryProvider);
    final now = DateTime.now();
    final pin = m.Pin(
      latitude: loc.latitude,
      longitude: loc.longitude,
      altitude: loc.altitude,
      accuracy: loc.accuracy,
      title: title,
      categoryId: categoryId,
      createdAt: now,
      updatedAt: now,
    );
    final id = await repo.addPin(pin);
    await loadRecent();

    if (mounted) {
      state = state.copyWith(
        isAcquiringFix: false,
        lastPosition: loc,
        accuracyLevel: level,
        accuracyLabel: locationSvc.formatAccuracy(loc.accuracy),
        statusText: 'Saved pin #$id',
      );
    }
    return id;
  }

  @override
  void dispose() {
    _pinsSub?.cancel();
    super.dispose();
  }
}
