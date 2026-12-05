import 'dart:math' as math;

class GeoUtils {
  static const double _earthRadiusMeters = 6371000.0;

  /// Calculates great-circle distance in meters using the Haversine formula.
  static double distanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final rLat1 = _degToRad(lat1);
    final rLat2 = _degToRad(lat2);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rLat1) *
            math.cos(rLat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusMeters * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  static String formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    if (meters < 10000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  static String formatCoordinates(
    double latitude,
    double longitude, {
    int decimals = 5,
  }) {
    return '${latitude.toStringAsFixed(decimals)}, ${longitude.toStringAsFixed(decimals)}';
  }

  static bool isValidLatitude(double lat) => !lat.isNaN && lat >= -90 && lat <= 90;

  static bool isValidLongitude(double lon) =>
      !lon.isNaN && lon >= -180 && lon <= 180;

  static Uri buildGeoUri(double latitude, double longitude, {String? label}) {
    final query = label != null && label.trim().isNotEmpty
        ? 'q=$latitude,$longitude(${Uri.encodeComponent(label.trim())})'
        : 'q=$latitude,$longitude';
    return Uri.parse('geo:$latitude,$longitude?$query');
  }

  static Uri buildGoogleMapsUrl(
    double latitude,
    double longitude, {
    String? label,
  }) {
    return Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '$latitude,$longitude',
    });
  }

  static Uri buildAppleMapsUrl(
    double latitude,
    double longitude, {
    String? label,
  }) {
    return Uri.https('maps.apple.com', '/', {
      'll': '$latitude,$longitude',
      if (label != null && label.trim().isNotEmpty) 'q': label.trim(),
    });
  }

  static Uri buildOpenStreetMapUrl(double latitude, double longitude) {
    return Uri.https('www.openstreetmap.org', '/', {
      'mlat': '$latitude',
      'mlon': '$longitude',
    });
  }
}
