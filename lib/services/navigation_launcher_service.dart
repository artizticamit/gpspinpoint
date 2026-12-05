import 'package:url_launcher/url_launcher.dart';

import '../utils/geo_utils.dart';

enum ExternalMapApp {
  systemDefault,
  googleMaps,
  appleMaps,
  openStreetMap,
}

class NavigationLauncherService {
  Future<bool> openExternalMap(
    double latitude,
    double longitude, {
    String? label,
    ExternalMapApp app = ExternalMapApp.systemDefault,
  }) async {
    final uri = switch (app) {
      ExternalMapApp.systemDefault =>
        GeoUtils.buildGeoUri(latitude, longitude, label: label),
      ExternalMapApp.googleMaps =>
        GeoUtils.buildGoogleMapsUrl(latitude, longitude, label: label),
      ExternalMapApp.appleMaps =>
        GeoUtils.buildAppleMapsUrl(latitude, longitude, label: label),
      ExternalMapApp.openStreetMap =>
        GeoUtils.buildOpenStreetMapUrl(latitude, longitude),
    };

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
      // Fallback to browser Google Maps if geo: scheme has no handler.
      if (app == ExternalMapApp.systemDefault) {
        final fallback =
            GeoUtils.buildGoogleMapsUrl(latitude, longitude, label: label);
        return await launchUrl(fallback, mode: LaunchMode.externalApplication);
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}
