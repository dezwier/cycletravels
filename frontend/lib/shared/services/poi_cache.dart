import '../models/osm_poi.dart';
import '../models/geo_bounds.dart';
import 'osm_poi_service.dart';

class PoiCacheEntry {
  final List<OsmPoi> pois;
  final DateTime timestamp;
  final GeoBounds bounds;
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
}

class PoiCache {
  final Map<String, PoiCacheEntry> _cache = {};
  static const Duration _ttl = Duration(minutes: 10);

  String _getCacheKey(GeoBounds bounds, List<String> categories) {
    final roundedSouth = bounds.south.toStringAsFixed(2);
    final roundedWest = bounds.west.toStringAsFixed(2);
    final roundedNorth = bounds.north.toStringAsFixed(2);
    final roundedEast = bounds.east.toStringAsFixed(2);
    final sortedCats = [...categories]..sort();
    return '${roundedSouth}_${roundedWest}_${roundedNorth}_${roundedEast}_${sortedCats.join(",")}';
  }

  List<OsmPoi>? get(GeoBounds bounds, List<String> categories) {
    final key = _getCacheKey(bounds, categories);
    final entry = _cache[key];

    if (entry == null || entry.isExpired(ttl: _ttl)) {
      if (entry != null) {
        _cache.remove(key);
      }
      return null;
    }

    return entry.pois.where((poi) {
      return bounds.contains(poi.position.latitude, poi.position.longitude);
    }).toList();
  }

  void put(GeoBounds bounds, List<String> categories, List<OsmPoi> pois) {
    final key = _getCacheKey(bounds, categories);
    _cache[key] = PoiCacheEntry(
      pois: pois,
      timestamp: DateTime.now(),
      bounds: bounds,
      categories: categories,
    );

    if (_cache.length > 50) {
      _cache.removeWhere((key, entry) => entry.isExpired(ttl: _ttl));
    }
  }

  void clear() {
    _cache.clear();
  }

  List<OsmPoi> getAllWithinBounds(GeoBounds bounds, List<String> categories) {
    final allPois = <OsmPoi>[];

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

    for (final entry in _cache.values) {
      if (entry.isExpired(ttl: _ttl)) continue;

      for (final poi in entry.pois) {
        if (!bounds.contains(poi.position.latitude, poi.position.longitude)) {
          continue;
        }

        var matchesCategory = false;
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
          if (!allPois.any((p) => p.id == poi.id)) {
            allPois.add(poi);
          }
        }
      }
    }

    return allPois;
  }

  bool hasCachedData(GeoBounds bounds, List<String> categories) {
    final sortedCats = [...categories]..sort();

    for (final entry in _cache.values) {
      if (entry.categories.length != sortedCats.length) continue;
      if (!entry.categories.every((cat) => sortedCats.contains(cat))) continue;
      if (entry.isExpired(ttl: _ttl)) continue;

      final hasPoisInBounds = entry.pois.any((poi) {
        return bounds.contains(poi.position.latitude, poi.position.longitude);
      });

      if (hasPoisInBounds) return true;
    }

    return false;
  }
}
