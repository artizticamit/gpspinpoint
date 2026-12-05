import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pinpoint/services/location_service.dart';

Position _pos(double lat, double lng, double accuracy) {
  return Position(
    latitude: lat,
    longitude: lng,
    timestamp: DateTime(2026, 1, 1),
    accuracy: accuracy,
    altitude: 10.0,
    altitudeAccuracy: 0.0,
    heading: 0.0,
    headingAccuracy: 0.0,
    speed: 0.0,
    speedAccuracy: 0.0,
  );
}

void main() {
  test('accuracy label mapping and formatting', () {
    final s = LocationService();
    expect(s.labelFromAccuracy(2), AccuracyLabel.excellent);
    expect(s.labelFromAccuracy(5), AccuracyLabel.excellent);
    expect(s.labelFromAccuracy(10), AccuracyLabel.good);
    expect(s.labelFromAccuracy(30), AccuracyLabel.moderate);
    expect(s.labelFromAccuracy(80), AccuracyLabel.poor);
    expect(s.labelFromAccuracy(500), AccuracyLabel.veryPoor);

    expect(s.labelText(AccuracyLabel.excellent), 'Excellent');
    expect(s.formatAccuracy(4.2), 'Excellent (±4m)');
  });

  test('getCurrentBest returns null when permission is denied', () async {
    final s = LocationService(
      permissionChecker: () async => false,
    );
    final res = await s.getCurrentBest();
    expect(res, isNull);
  });

  test('getCurrentBest picks highest accuracy position from stream', () async {
    final s = LocationService(
      permissionChecker: () async => true,
      positionStreamFactory: () => Stream.fromIterable([
        _pos(10.0, 20.0, 35.0),
        _pos(10.001, 20.001, 18.0),
        _pos(10.002, 20.002, 4.0),
        _pos(10.003, 20.003, 50.0),
      ]),
    );

    final res = await s.getCurrentBest(desiredAccuracyMeters: 10);
    expect(res, isNotNull);
    expect(res!.accuracy, 4.0);
    expect(res.latitude, 10.002);
  });

  test('getCurrentBest falls back to currentPositionFetcher on empty stream',
      () async {
    final s2 = LocationService(
      permissionChecker: () async => true,
      positionStreamFactory: () => const Stream.empty(),
      currentPositionFetcher: () async => _pos(37.77, -122.41, 12.0),
    );
    final res = await s2.getCurrentBest();
    expect(res, isNotNull);
    expect(res!.latitude, closeTo(37.77, 0.001));
  });
}
