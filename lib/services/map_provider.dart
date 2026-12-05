import 'package:flutter/widgets.dart';

abstract class MapProviderInterface {
  String get providerName;
  String get styleString;
  bool get hasCustomApiKey;
  Widget buildMap({required Widget child});
}
