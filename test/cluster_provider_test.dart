import 'package:flutter_test/flutter_test.dart';
import 'package:pinpoint/maps/cluster_provider.dart';
import 'package:pinpoint/models/pin.dart';

Pin _makePin(int id, double lat, double lng) {
  final now = DateTime(2026, 1, 1);
  return Pin(
    id: id,
    latitude: lat,
    longitude: lng,
    accuracy: 5.0,
    title: 'Pin $id',
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  final provider = ClusterProvider();

  test('returns empty list for empty pins', () {
    expect(provider.clusterPins([], zoom: 10), isEmpty);
  });

  test('clusters nearby pins at low zoom and computes centroid', () {
    final pins = [
      _makePin(1, 37.7749, -122.4194),
      _makePin(2, 37.7751, -122.4192),
      _makePin(3, 40.7128, -74.0060),
    ];

    final clusters = provider.clusterPins(pins, zoom: 5.0);
    expect(clusters.length, 2);

    final sfCluster = clusters.firstWhere((c) => c.count == 2);
    expect(sfCluster.isCluster, isTrue);
    expect(sfCluster.centerLatitude, closeTo(37.7750, 0.0001));
    expect(sfCluster.centerLongitude, closeTo(-122.4193, 0.0001));
  });

  test('does not cluster at high zoom levels', () {
    final pins = [
      _makePin(1, 37.7749, -122.4194),
      _makePin(2, 37.7750, -122.4193),
    ];

    final clusters = provider.clusterPins(pins, zoom: 16.0);
    expect(clusters.length, 2);
    expect(clusters.every((c) => !c.isCluster), isTrue);
  });
}
