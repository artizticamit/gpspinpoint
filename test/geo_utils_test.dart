import 'package:flutter_test/flutter_test.dart';
import 'package:pinpoint/utils/geo_utils.dart';

void main() {
  test('distanceMeters and formatting', () {
    final dist = GeoUtils.distanceMeters(37.7749, -122.4194, 37.7849, -122.4194);
    expect(dist, closeTo(1111.9, 5.0));

    expect(GeoUtils.formatDistance(42.4), '42 m');
    expect(GeoUtils.formatDistance(1540), '1.54 km');
    expect(GeoUtils.formatDistance(15400), '15.4 km');
    expect(GeoUtils.formatCoordinates(37.7749123, -122.4194123, decimals: 4),
        '37.7749, -122.4194');
  });

  test('coordinate validation and map URIs', () {
    expect(GeoUtils.isValidLatitude(90), isTrue);
    expect(GeoUtils.isValidLatitude(-90), isTrue);
    expect(GeoUtils.isValidLatitude(90.1), isFalse);
    expect(GeoUtils.isValidLongitude(180), isTrue);
    expect(GeoUtils.isValidLongitude(-180), isTrue);
    expect(GeoUtils.isValidLongitude(-180.5), isFalse);

    final geo = GeoUtils.buildGeoUri(37.77, -122.41, label: 'Camp');
    expect(geo.scheme, 'geo');
    expect(geo.toString(), contains('37.77,-122.41'));

    final gmaps = GeoUtils.buildGoogleMapsUrl(37.77, -122.41);
    expect(gmaps.host, 'www.google.com');
    expect(gmaps.queryParameters['query'], '37.77,-122.41');

    final osm = GeoUtils.buildOpenStreetMapUrl(37.77, -122.41);
    expect(osm.host, 'www.openstreetmap.org');
  });
}
