import 'package:flutter_map/flutter_map.dart';
import '../models/osm_poi.dart';
import 'osm_poi_service.dart';

class PoiCacheEntry {
  final List<OsmPoi> pois;
  final DateTime timestamp;
  final LatLngBounds bounds;
  final List<String> categories;

  PoiCacheEntry({
    required this.pois,
    required this.timestamp,
    required this.bounds,
    required this.categories,
  });

  bool isExpired({Duration ttl = const Duration(minutes: 10)}) {
    return DateTime.now().difference(timestamp) > ttl;
  }

  bool matches(LatLngBounds bounds, List<String> categories) {
    if (categories.length != this.categories.length) return false;
    if (!categories.every((cat) => this.categories.contains(cat))) return false;
    
    // Check if bounds overlap significantly (at least 50%)
    return _boundsOverlap(this.bounds, bounds);
  }

  bool _boundsOverlap(LatLngBounds bounds1, LatLngBounds bounds2) {
    // Check if bounds overlap by at least 50%
    final overlapLat = (bounds1.north < bounds2.south || bounds1.south > bounds2.north) 
        ? 0.0 
        : (bounds1.north < bounds2.north ? bounds1.north : bounds2.north) - 
          (bounds1.south > bounds2.south ? bounds1.south : bounds2.south);
    
    final overlapLon = (bounds1.east < bounds2.west || bounds1.west > bounds2.east) 
        ? 0.0 
        : (bounds1.east < bounds2.east ? bounds1.east : bounds2.east) - 
          (bounds1.west > bounds2.west ? bounds1.west : bounds2.west);
    
    final bounds1Area = (bounds1.north - bounds1.south) * (bounds1.east - bounds1.west);
    final overlapArea = overlapLat * overlapLon;
    
    return overlapArea >= (bounds1Area * 0.5);
  }
}

class PoiCache {
  final Map<String, PoiCacheEntry> _cache = {};
  static const Duration _ttl = Duration(minutes: 10);

  String _getCacheKey(LatLngBounds bounds, List<String> categories) {
    // Create a key based on rounded bounds and sorted categories
    final roundedSouth = bounds.south.toStringAsFixed(2);
    final roundedWest = bounds.west.toStringAsFixed(2);
    final roundedNorth = bounds.north.toStringAsFixed(2);
    final roundedEast = bounds.east.toStringAsFixed(2);
    final sortedCats = [...categories]..sort();
    return '${roundedSouth}_${roundedWest}_${roundedNorth}_${roundedEast}_${sortedCats.join(",")}';
  }

  List<OsmPoi>? get(LatLngBounds bounds, List<String> categories) {
    final key = _getCacheKey(bounds, categories);
    final entry = _cache[key];
    
    if (entry == null || entry.isExpired(ttl: _ttl)) {
      if (entry != null) {
        _cache.remove(key); // Remove expired entry
      }
      return null;
    }

    // Filter POIs that are within the requested bounds
    return entry.pois.where((poi) {
      return poi.position.latitude >= bounds.south &&
             poi.position.latitude <= bounds.north &&
             poi.position.longitude >= bounds.west &&
             poi.position.longitude <= bounds.east;
    }).toList();
  }

  void put(LatLngBounds bounds, List<String> categories, List<OsmPoi> pois) {
    final key = _getCacheKey(bounds, categories);
    _cache[key] = PoiCacheEntry(
      pois: pois,
      timestamp: DateTime.now(),
      bounds: bounds,
      categories: categories,
    );

    // Clean up expired entries periodically
    if (_cache.length > 50) {
      _cache.removeWhere((key, entry) => entry.isExpired(ttl: _ttl));
    }
  }

  void clear() {
    _cache.clear();
  }
  
  /// Get all cached POIs that fall within the given bounds and match the requested categories
  /// Filters POIs by their actual OSM tags, not just cache key match
  List<OsmPoi> getAllWithinBounds(LatLngBounds bounds, List<String> categories) {
    final allPois = <OsmPoi>[];
    
    // Build category tag filters (e.g., 'bike_shop' -> 'shop=bicycle')
    final categoryTagFilters = <String, String>{};
    for (final category in categories) {
      final tag = OsmPoiService.poiCategories[category];
      if (tag != null) {
        categoryTagFilters[category] = tag;
      }
    }
    
    if (categoryTagFilters.isEmpty) {
      return allPois;
    }
    
    // Go through all cache entries
    for (final entry in _cache.values) {
      // Check if entry is not expired
      if (entry.isExpired(ttl: _ttl)) continue;
      
      // Get POIs that are within the requested bounds and match category filters
      for (final poi in entry.pois) {
        // Check bounds
        if (poi.position.latitude < bounds.south ||
            poi.position.latitude > bounds.north ||
            poi.position.longitude < bounds.west ||
            poi.position.longitude > bounds.east) {
          continue;
        }
        
        // Check if POI matches any of the requested categories
        bool matchesCategory = false;
        for (final categoryTag in categoryTagFilters.values) {
          final parts = categoryTag.split('=');
          if (parts.length == 2) {
            final key = parts[0];
            final value = parts[1];
            if (poi.tags?[key] == value) {
              matchesCategory = true;
              break;
            }
          }
        }
        
        if (matchesCategory) {
          // Avoid duplicates
          if (!allPois.any((p) => p.id == poi.id)) {
            allPois.add(poi);
          }
        }
      }
    }
    
    return allPois;
  }
  
  /// Check if we have cached data for the given bounds and categories
  bool hasCachedData(LatLngBounds bounds, List<String> categories) {
    final sortedCats = [...categories]..sort();
    
    for (final entry in _cache.values) {
      if (entry.categories.length != sortedCats.length) continue;
      if (!entry.categories.every((cat) => sortedCats.contains(cat))) continue;
      if (entry.isExpired(ttl: _ttl)) continue;
      
      // Check if any POIs from this entry are within bounds
      final hasPoisInBounds = entry.pois.any((poi) {
        return poi.position.latitude >= bounds.south &&
               poi.position.latitude <= bounds.north &&
               poi.position.longitude >= bounds.west &&
               poi.position.longitude <= bounds.east;
      });
      
      if (hasPoisInBounds) return true;
    }
    
    return false;
  }
}

