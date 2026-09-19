import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/osm_poi.dart';
import '../models/geo_bounds.dart';
import 'poi_cache.dart';

class OsmPoiService {
  static const String _overpassUrl = 'https://overpass-api.de/api/interpreter';
  final PoiCache _cache = PoiCache();

  static const Map<String, String> poiCategories = {
    'bike_shop': 'shop=bicycle',
    'camping': 'tourism=camp_site',
    'water': 'amenity=drinking_water',
    'viewpoint': 'tourism=viewpoint',
  };

  Future<List<OsmPoi>> fetchPoisInBounds({
    required GeoBounds bounds,
    List<String>? categories,
    int timeout = 60,
    bool useCache = true,
  }) async {
    final activeCategories = categories ?? poiCategories.keys.toList();

    if (useCache) {
      final cached = _cache.get(bounds, activeCategories);
      if (cached != null) {
        return cached;
      }
    }

    final query = _buildOverpassQuery(bounds, activeCategories, timeout);

    try {
      final response = await http.post(
        Uri.parse(_overpassUrl),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'data': query},
      ).timeout(Duration(seconds: timeout + 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final pois = _parseOverpassResponse(data);

        if (useCache) {
          _cache.put(bounds, activeCategories, pois);
        }

        return pois;
      } else if (response.statusCode == 504) {
        throw Exception(
          'Query timeout: The area might be too large. Try zooming in more.',
        );
      } else if (response.statusCode == 429) {
        throw Exception(
          'Rate limit exceeded: Please wait a moment before trying again.',
        );
      } else {
        throw Exception('Failed to fetch POIs: Server returned ${response.statusCode}');
      }
    } on TimeoutException {
      throw Exception(
        'Request timeout: The area might be too large. Try zooming in more.',
      );
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Error fetching POIs: $e');
    }
  }

  String _buildOverpassQuery(
    GeoBounds bounds,
    List<String>? categories,
    int timeout,
  ) {
    final south = bounds.south;
    final west = bounds.west;
    final north = bounds.north;
    final east = bounds.east;

    final tagFilters = (categories != null && categories.isNotEmpty)
        ? categories
            .map((cat) => poiCategories[cat])
            .whereType<String>()
            .toList()
        : poiCategories.values.toList();

    final queries = tagFilters.map((tag) {
      final parts = tag.split('=');
      if (parts.length == 2) {
        final key = parts[0];
        final value = parts[1];
        return 'node["$key"="$value"]($south,$west,$north,$east);\n  way["$key"="$value"]($south,$west,$north,$east);\n  relation["$key"="$value"]($south,$west,$north,$east);';
      }
      return '';
    }).where((q) => q.isNotEmpty).join('\n  ');

    return '''
[out:json][timeout:$timeout];
(
  $queries
);
out center meta;
''';
  }

  List<OsmPoi> _parseOverpassResponse(Map<String, dynamic> data) {
    final elements = data['elements'] as List<dynamic>? ?? [];
    final pois = <OsmPoi>[];

    for (final element in elements) {
      try {
        final elemMap = element as Map<String, dynamic>;

        if (elemMap['type'] == 'node') {
          final lat = elemMap['lat'] as num?;
          final lon = elemMap['lon'] as num?;

          if (lat != null && lon != null && elemMap['tags'] != null) {
            pois.add(OsmPoi.fromJson({
              'id': elemMap['id'],
              'lat': lat,
              'lon': lon,
              'tags': elemMap['tags'],
            }));
          }
        } else if (elemMap['type'] == 'way' || elemMap['type'] == 'relation') {
          final center = elemMap['center'] as Map<String, dynamic>?;
          if (center != null && elemMap['tags'] != null) {
            final lat = center['lat'] as num?;
            final lon = center['lon'] as num?;

            if (lat != null && lon != null) {
              pois.add(OsmPoi.fromJson({
                'id': elemMap['id'],
                'lat': lat,
                'lon': lon,
                'tags': elemMap['tags'],
              }));
            }
          }
        }
      } catch (_) {
        continue;
      }
    }

    return pois;
  }

  List<OsmPoi> getAllCachedPois({
    required GeoBounds bounds,
    required List<String> categories,
  }) {
    return _cache.getAllWithinBounds(bounds, categories);
  }

  void cachePois({
    required GeoBounds bounds,
    required List<String> categories,
    required List<OsmPoi> pois,
  }) {
    _cache.put(bounds, categories, pois);
  }

  bool hasCachedData({
    required GeoBounds bounds,
    required List<String> categories,
  }) {
    return _cache.hasCachedData(bounds, categories);
  }
}
