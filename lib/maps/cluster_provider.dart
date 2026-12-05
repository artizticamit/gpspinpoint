import 'dart:math' as math;

import '../models/pin.dart';

class PinCluster {
  final double centerLatitude;
  final double centerLongitude;
  final List<Pin> pins;

  const PinCluster({
    required this.centerLatitude,
    required this.centerLongitude,
    required this.pins,
  });

  int get count => pins.length;
  bool get isCluster => pins.length > 1;
  Pin get primaryPin => pins.first;
}

class ClusterProvider {
  /// Groups pins into spatial grid clusters for the given Web Mercator [zoom].
  ///
  /// Above [clusterMaxZoom], each pin is returned individually so users can
  /// tap overlapping markers directly at street level.
  List<PinCluster> clusterPins(
    List<Pin> pins, {
    required double zoom,
    double cellSizePx = 64.0,
    double clusterMaxZoom = 14.5,
  }) {
    if (pins.isEmpty) return const [];

    if (zoom >= clusterMaxZoom || cellSizePx <= 0) {
      return pins
          .map(
            (p) => PinCluster(
              centerLatitude: p.latitude,
              centerLongitude: p.longitude,
              pins: [p],
            ),
          )
          .toList();
    }

    final scale = 256.0 * math.pow(2.0, zoom.clamp(0.0, 22.0));
    final buckets = <String, List<Pin>>{};

    for (final pin in pins) {
      final px = _lonToPixelX(pin.longitude, scale);
      final py = _latToPixelY(pin.latitude, scale);
      final cellX = (px / cellSizePx).floor();
      final cellY = (py / cellSizePx).floor();
      final key = '$cellX:$cellY';
      buckets.putIfAbsent(key, () => []).add(pin);
    }

    return buckets.values.map((group) {
      if (group.length == 1) {
        final p = group.first;
        return PinCluster(
          centerLatitude: p.latitude,
          centerLongitude: p.longitude,
          pins: group,
        );
      }
      var sumLat = 0.0;
      var sumLng = 0.0;
      for (final p in group) {
        sumLat += p.latitude;
        sumLng += p.longitude;
      }
      return PinCluster(
        centerLatitude: sumLat / group.length,
        centerLongitude: sumLng / group.length,
        pins: group,
      );
    }).toList();
  }

  double _lonToPixelX(double lon, double scale) {
    final clamped = lon.clamp(-180.0, 180.0);
    return ((clamped + 180.0) / 360.0) * scale;
  }

  double _latToPixelY(double lat, double scale) {
    final clamped = lat.clamp(-85.05112878, 85.05112878);
    final rad = clamped * math.pi / 180.0;
    final mercN = math.log(math.tan((math.pi / 4.0) + (rad / 2.0)));
    return (0.5 - mercN / (2.0 * math.pi)) * scale;
  }
}
