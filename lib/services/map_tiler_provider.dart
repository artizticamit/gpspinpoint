import 'package:flutter/widgets.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../config/app_config.dart';
import 'map_provider.dart';

class MapTilerProvider implements MapProviderInterface {
  final String apiKey;
  final String? customStyleUrl;

  MapTilerProvider({String? apiKey, String? styleUrl})
      : apiKey = apiKey ?? AppConfig.mapTilerApiKey,
        customStyleUrl = styleUrl;

  @override
  bool get hasCustomApiKey => apiKey.trim().isNotEmpty;

  @override
  String get providerName =>
      hasCustomApiKey ? 'MapTiler Streets' : 'MapLibre Demo Tiles';

  @override
  String get styleString {
    if (customStyleUrl != null && customStyleUrl!.isNotEmpty) {
      return customStyleUrl!;
    }
    if (hasCustomApiKey) {
      return 'https://api.maptiler.com/maps/streets/style.json?key=$apiKey';
    }
    return ml.MapLibreStyles.demo;
  }

  @override
  Widget buildMap({required Widget child}) {
    return child;
  }
}
