import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_map/flutter_map.dart';
import '../models/osm_poi.dart';
import 'poi_cache.dart';

class OsmPoiService {
  static const String _overpassUrl = 'https://overpass-api.de/api/interpreter';
  final PoiCache _cache = PoiCache();
  
  // Only keep: bike shops, camping, water, viewpoint
  static const Map<String, String> poiCategories = {
    'bike_shop': 'shop=bicycle',
    'camping': 'tourism=camp_site',
    'water': 'amenity=drinking_water',
    'viewpoint': 'tourism=viewpoint',
  };

  /// Fetch POIs within the given bounds
  /// [bounds] - The geographic bounds to search within
  /// [categories] - Optional list of category keys to filter by (e.g., ['bike_shop', 'camping'])
  /// [timeout] - Request timeout in seconds (default: 60)
  /// [useCache] - Whether to use cache (default: true)
  Future<List<OsmPoi>> fetchPoisInBounds({
    required LatLngBounds bounds,
    List<String>? categories,
    int timeout = 60,
    bool useCache = true,
  }) async {
    final activeCategories = categories ?? poiCategories.keys.toList();
    
    // Check cache first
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
      ).timeout(Duration(seconds: timeout + 10)); // Add extra timeout for HTTP request

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final pois = _parseOverpassResponse(data);
        
        // Cache the results
        if (useCache) {
          _cache.put(bounds, activeCategories, pois);
        }
        
        return pois;
      } else if (response.statusCode == 504) {
        print('Overpass API timeout (504): The query took too long. Try zooming in more or reducing the area.');
        throw Exception('Query timeout: The area might be too large. Try zooming in more.');
      } else if (response.statusCode == 429) {
        print('Overpass API rate limit (429): Too many requests. Please wait a moment.');
        throw Exception('Rate limit exceeded: Please wait a moment before trying again.');
      } else {
        print('Failed to fetch POIs: ${response.statusCode}');
        throw Exception('Failed to fetch POIs: Server returned ${response.statusCode}');
      }
    } on TimeoutException {
      print('Request timeout: The query took too long.');
      throw Exception('Request timeout: The area might be too large. Try zooming in more.');
    } catch (e) {
      if (e is Exception) rethrow;
      print('Error fetching POIs: $e');
      throw Exception('Error fetching POIs: $e');
    }
  }

  String _buildOverpassQuery(LatLngBounds bounds, List<String>? categories, int timeout) {
    final south = bounds.south;
    final west = bounds.west;
    final north = bounds.north;
    final east = bounds.east;

    // Use provided categories or default to all available
    final tagFilters = (categories != null && categories.isNotEmpty)
        ? categories.map((cat) => poiCategories[cat]).whereType<String>().toList()
        : poiCategories.values.toList();

    // Build separate queries for each tag filter (Overpass QL doesn't support OR in tag filters easily)
    final queries = tagFilters.map((tag) {
      final parts = tag.split('=');
      if (parts.length == 2) {
        final key = parts[0];
        final value = parts[1];
        return 'node["$key"="$value"]($south,$west,$north,$east);\n  way["$key"="$value"]($south,$west,$north,$east);\n  relation["$key"="$value"]($south,$west,$north,$east);';
      }
      return '';
    }).where((q) => q.isNotEmpty).join('\n  ');

    // Overpass QL query - union all results
    final query = '''
[out:json][timeout:$timeout];
(
  $queries
);
out center meta;
''';

    return query;
  }

  List<OsmPoi> _parseOverpassResponse(Map<String, dynamic> data) {
    final elements = data['elements'] as List<dynamic>? ?? [];
    final pois = <OsmPoi>[];

    for (final element in elements) {
      try {
        final elemMap = element as Map<String, dynamic>;
        
        // Handle nodes (point features)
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
        }
        // Handle ways and relations (they have center coordinates)
        else if (elemMap['type'] == 'way' || elemMap['type'] == 'relation') {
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
      } catch (e) {
        print('Error parsing POI element: $e');
        continue;
      }
    }

    return pois;
  }
  
  /// Get all cached POIs within the given bounds
  List<OsmPoi> getAllCachedPois({
    required LatLngBounds bounds,
    required List<String> categories,
  }) {
    return _cache.getAllWithinBounds(bounds, categories);
  }
  
  /// Manually cache POIs
  void cachePois({
    required LatLngBounds bounds,
    required List<String> categories,
    required List<OsmPoi> pois,
  }) {
    _cache.put(bounds, categories, pois);
  }
  
  /// Check if we have cached data for the given bounds
  bool hasCachedData({
    required LatLngBounds bounds,
    required List<String> categories,
  }) {
    return _cache.hasCachedData(bounds, categories);
  }
}

