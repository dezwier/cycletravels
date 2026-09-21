import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/map_config.dart';

typedef ReverseGeocodeFn =
    Future<String?> Function({required double lat, required double lng});

String coordinateLabel({required double lat, required double lng}) {
  return '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}

String? addressFromGeocodeJson(Object? raw) {
  if (raw is! Map) return null;
  final features = raw['features'];
  if (features is! List || features.isEmpty) return null;
  final feature = features.first;
  if (feature is! Map) return null;
  final placeName = feature['place_name'] as String?;
  if (placeName != null && placeName.trim().isNotEmpty) {
    final parts = placeName
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length >= 2) return '${parts[0]}, ${parts[1]}';
    return parts.first;
  }
  final text = feature['text'] as String?;
  if (text != null && text.trim().isNotEmpty) return text.trim();
  return null;
}

Future<String?> reverseGeocodeAddress({
  required double lat,
  required double lng,
  http.Client? client,
}) async {
  final token = MapConfig.mapboxAccessToken;
  if (token.isEmpty) return null;
  final uri = Uri.https('api.mapbox.com', '/geocoding/v5/mapbox.places/$lng,$lat.json', {
    'access_token': token,
    'limit': '1',
    'types': 'address,poi,place,locality,neighborhood',
  });
  final ownsClient = client == null;
  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient.get(uri).timeout(const Duration(seconds: 6));
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    return addressFromGeocodeJson(jsonDecode(response.body));
  } catch (_) {
    return null;
  } finally {
    if (ownsClient) httpClient.close();
  }
}
