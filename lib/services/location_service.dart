import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

enum AccuracyLabel { excellent, good, moderate, poor, veryPoor }

typedef PermissionChecker = Future<bool> Function();
typedef PositionStreamFactory = Stream<Position> Function();
typedef CurrentPositionFetcher = Future<Position> Function();
typedef LastKnownPositionFetcher = Future<Position?> Function();

class LocationService {
  final PermissionChecker? _permissionChecker;
  final PositionStreamFactory? _positionStreamFactory;
  final CurrentPositionFetcher? _currentPositionFetcher;
  final LastKnownPositionFetcher? _lastKnownPositionFetcher;

  LocationService({
    PermissionChecker? permissionChecker,
    PositionStreamFactory? positionStreamFactory,
    CurrentPositionFetcher? currentPositionFetcher,
    LastKnownPositionFetcher? lastKnownPositionFetcher,
  })  : _permissionChecker = permissionChecker,
        _positionStreamFactory = positionStreamFactory,
        _currentPositionFetcher = currentPositionFetcher,
        _lastKnownPositionFetcher = lastKnownPositionFetcher;

  Future<bool> checkPermission() async {
    final checker = _permissionChecker;
    if (checker != null) {
      return checker();
    }
    final status = await Permission.location.status;
    if (status.isGranted) return true;
    final result = await Permission.location.request();
    return result.isGranted;
  }

  AccuracyLabel labelFromAccuracy(double meters) {
    if (meters <= 5) return AccuracyLabel.excellent;
    if (meters <= 15) return AccuracyLabel.good;
    if (meters <= 50) return AccuracyLabel.moderate;
    if (meters <= 100) return AccuracyLabel.poor;
    return AccuracyLabel.veryPoor;
  }

  String labelText(AccuracyLabel label) {
    switch (label) {
      case AccuracyLabel.excellent:
        return 'Excellent';
      case AccuracyLabel.good:
        return 'Good';
      case AccuracyLabel.moderate:
        return 'Moderate';
      case AccuracyLabel.poor:
        return 'Poor';
      case AccuracyLabel.veryPoor:
        return 'Very Poor';
    }
  }

  String formatAccuracy(double meters) {
    final label = labelText(labelFromAccuracy(meters));
    return '$label (±${meters.toStringAsFixed(0)}m)';
  }

  Future<Position?> getLastKnown() async {
    try {
      final fetcher = _lastKnownPositionFetcher;
      if (fetcher != null) {
        return await fetcher();
      }
      return await Geolocator.getLastKnownPosition();
    } catch (_) {
      return null;
    }
  }

  Future<Position?> getCurrentBest({
    Duration maxWait = const Duration(seconds: 10),
    double desiredAccuracyMeters = 10,
  }) async {
    final hasPermission = await checkPermission();
    if (!hasPermission) return null;

    final completer = Completer<Position?>();
    Position? best;
    StreamSubscription<Position>? sub;
    Timer? timer;

    void finish(Position? result) {
      timer?.cancel();
      sub?.cancel();
      if (!completer.isCompleted) {
        completer.complete(result);
      }
    }

    try {
      final streamFactory = _positionStreamFactory;
      final stream = streamFactory != null
          ? streamFactory()
          : Geolocator.getPositionStream(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.best,
                distanceFilter: 0,
              ),
            );

      timer = Timer(maxWait, () => finish(best));

      sub = stream.listen(
        (pos) {
          if (best == null || pos.accuracy < best!.accuracy) {
            best = pos;
          }
          if (pos.accuracy <= desiredAccuracyMeters) {
            finish(best);
          }
        },
        onError: (_) {
          if (best != null) {
            finish(best);
          }
        },
        onDone: () => finish(best),
      );

      final streamedResult = await completer.future;
      if (streamedResult != null) return streamedResult;

      final currentFetcher = _currentPositionFetcher;
      if (currentFetcher != null) {
        return await currentFetcher();
      }
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
        timeLimit: const Duration(seconds: 5),
      );
    } catch (_) {
      timer?.cancel();
      await sub?.cancel();
      return best;
    }
  }
}
