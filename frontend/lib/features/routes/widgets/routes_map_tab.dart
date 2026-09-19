import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import '../../../shared/services/osm_poi_service.dart';
import '../../../shared/models/osm_poi.dart';

class RoutesMapTab extends StatefulWidget {
  const RoutesMapTab({super.key});

  @override
  State<RoutesMapTab> createState() => _RoutesMapTabState();
}

class _RoutesMapTabState extends State<RoutesMapTab> {
  final MapController _mapController = MapController();
  final double _initialZoom = 4.0;
  final LatLng _initialCenter = const LatLng(51.0, 4.0); // Default to Belgium/Netherlands area
  final OsmPoiService _poiService = OsmPoiService();
  
  List<OsmPoi> _displayedPois = []; // POIs to display on map
  bool _isDownloadingPois = false;
  bool _useCacheOnly = false; // When true, only load from cache
  Timer? _debounceTimer;
  
  // POI category filters - only keep: bike_shop, camping, water, viewpoint
  final Map<String, bool> _poiFilters = {
    'bike_shop': true,
    'camping': false,
    'water': false,
    'viewpoint': false,
  };
  
  // Category metadata for display
  final Map<String, Map<String, dynamic>> _categoryInfo = {
    'bike_shop': {'label': 'Bike Shop', 'icon': Icons.pedal_bike, 'color': Color.fromARGB(255, 255, 34, 34)},
    'camping': {'label': 'Camping', 'icon': Icons.forest, 'color': Colors.green.shade800},
    'water': {'label': 'Water', 'icon': Icons.water_drop, 'color': Colors.blue},
    'viewpoint': {'label': 'Viewpoint', 'icon': Icons.camera_alt, 'color': const Color.fromARGB(255, 255, 184, 5)},
  };

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  void _loadPoisFromCache() {
    if (!_useCacheOnly) return;
    
    final currentBounds = _mapController.camera.visibleBounds;
    
    // Get active categories
    final activeCategories = _poiFilters.entries
        .where((entry) => entry.value)
        .map((entry) => entry.key)
        .toList();
    
    if (activeCategories.isEmpty) {
      setState(() {
        _displayedPois = [];
      });
      return;
    }
    
    // Load POIs from cache for current view
    final cachedPois = _poiService.getAllCachedPois(
      bounds: currentBounds,
      categories: activeCategories,
    );
    
    setState(() {
      _displayedPois = cachedPois;
    });
  }
  
  Future<void> _downloadPoisForCurrentView() async {
    if (_isDownloadingPois) return;
    
    final currentZoom = _mapController.camera.zoom;
    final currentBounds = _mapController.camera.visibleBounds;
    
    if (currentZoom < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please zoom in more to download POIs')),
      );
      return;
    }
    
    // Get active categories
    final activeCategories = _poiFilters.entries
        .where((entry) => entry.value)
        .map((entry) => entry.key)
        .toList();
    
    if (activeCategories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enable at least one POI category')),
      );
      return;
    }
    
    setState(() {
      _isDownloadingPois = true;
    });
    
    try {
      // Fetch and cache POIs for current bounds
      final pois = await _poiService.fetchPoisInBounds(
        bounds: currentBounds,
        categories: activeCategories,
        useCache: false, // Force fresh fetch
      );
      
      if (mounted) {
        // Cache the results
        _poiService.cachePois(
          bounds: currentBounds,
          categories: activeCategories,
          pois: pois,
        );
        
        // Enable cache-only mode and load POIs for current view
        setState(() {
          _useCacheOnly = true;
          _isDownloadingPois = false;
        });
        
        // Load POIs from cache for current view
        _loadPoisFromCache();
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Downloaded ${pois.length} POIs. Now loading from cache.'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloadingPois = false;
        });
        final errorMessage = e.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            duration: const Duration(seconds: 4),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  void _togglePoiFilter(String category) {
    setState(() {
      _poiFilters[category] = !(_poiFilters[category] ?? false);
    });
    // Reload POIs from cache with new filter (if cache-only mode is enabled)
    if (_useCacheOnly) {
      _loadPoisFromCache();
    }
  }
  
  IconData _getIconForPoi(OsmPoi poi) {
    if (poi.type == null) return Icons.place;
    
    switch (poi.type) {
      case 'bicycle':
        return Icons.pedal_bike;
      case 'drinking_water':
        return Icons.water_drop;
      case 'camp_site':
        return Icons.forest;
      case 'viewpoint':
        return Icons.camera_alt;
      default:
        return Icons.place;
    }
  }
  
  Color _getColorForPoi(OsmPoi poi) {
    if (poi.type == null) return Colors.blue;
    
    switch (poi.type) {
      case 'bicycle':
        return const Color.fromARGB(255, 255, 34, 34);
      case 'drinking_water':
        return Colors.blue;
      case 'camp_site':
        return Colors.green.shade800;
      case 'viewpoint':
        return const Color.fromARGB(255, 255, 184, 5);
      default:
        return Colors.blue;
    }
  }

  String _getMapTileUrl(BuildContext context) {
    // Check if the app is in dark mode
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    
    if (isDarkMode) {
      // Dark map theme (CartoDB Dark Matter)
      return 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png';
    } else {
      // Positron (light map theme)
      return 'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    
    // Define map boundaries (valid latitude/longitude ranges for Web Mercator)
    // Latitude: -85 to 85 (Web Mercator projection limits)
    // Longitude: -180 to 180 (full world)
    final bounds = LatLngBounds(
      const LatLng(-85.0, -180.0), // Southwest corner
      const LatLng(85.0, 180.0),   // Northeast corner
    );
    
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: _initialCenter,
          initialZoom: _initialZoom,
          minZoom: 1.0,
          maxZoom: 20.0,
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
          ),
          cameraConstraint: CameraConstraint.contain(
            bounds: bounds,
          ),
          onMapEvent: (MapEvent event) {
            // Only reload from cache when map moves or zooms (if cache-only mode is enabled)
            if (_useCacheOnly && (event is MapEventMove || event is MapEventScrollWheelZoom || event is MapEventFlingAnimation)) {
              // Debounce cache loading
              _debounceTimer?.cancel();
              _debounceTimer = Timer(const Duration(milliseconds: 300), () {
                _loadPoisFromCache();
              });
            }
          },
        ),
        children: [
          TileLayer(
            urlTemplate: _getMapTileUrl(context),
            subdomains: const ['a', 'b', 'c'],
            userAgentPackageName: 'com.cycletravels.app',
            tileProvider: CancellableNetworkTileProvider(),
            maxZoom: 19,
            maxNativeZoom: 19,
            // Update tiles when theme changes
            key: ValueKey(isDarkMode ? 'dark' : 'light'),
          ),
          MarkerLayer(
            markers: _displayedPois.map((poi) {
              final color = _getColorForPoi(poi);
              return Marker(
                point: poi.position,
                width: 28,
                height: 28,
                child: GestureDetector(
                  onTap: () => _showPoiInfo(context, poi),
                  child: Container(
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white,
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 3,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Icon(
                      _getIconForPoi(poi),
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
          // Floating download button
          Positioned(
            bottom: 16,
            right: 16,
            child: FloatingActionButton.small(
              onPressed: _isDownloadingPois ? null : _downloadPoisForCurrentView,
              tooltip: _useCacheOnly ? 'Using cached POIs' : 'Download POIs for current view',
              child: _isDownloadingPois
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Icon(_useCacheOnly ? Icons.cloud_done : Icons.cloud_download),
            ),
          ),
          // Floating filter buttons
          Positioned(
            top: 16,
            right: 16,
            child: Container(
              constraints: const BoxConstraints(maxHeight: 400),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: _poiFilters.keys.map((category) {
                    final isActive = _poiFilters[category] ?? false;
                    final info = _categoryInfo[category] ?? {};
                    final label = info['label'] as String? ?? category;
                    final icon = info['icon'] as IconData? ?? Icons.place;
                    final color = info['color'] as Color? ?? Colors.blue;
                    
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: isActive ? color : Colors.grey[300],
                        borderRadius: BorderRadius.circular(24),
                        elevation: 2,
                        child: InkWell(
                          onTap: () => _togglePoiFilter(category),
                          borderRadius: BorderRadius.circular(24),
                          child: Container(
                            width: 120, // Fixed width for all buttons
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  icon,
                                  color: isActive ? Colors.white : Colors.grey[700],
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      color: isActive ? Colors.white : Colors.grey[700],
                                      fontSize: 12,
                                      fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  void _showPoiInfo(BuildContext context, OsmPoi poi) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _getIconForPoi(poi),
                  color: _getColorForPoi(poi),
                  size: 32,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    poi.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            if (poi.type != null) ...[
              const SizedBox(height: 8),
              Text(
                'Type: ${poi.type}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            if (poi.tags != null && poi.tags!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Details:',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              ...poi.tags!.entries.take(5).map((entry) {
                if (entry.key == 'name' || entry.key == 'name:en') {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '${entry.key}: ${entry.value}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                );
              }),
            ],
            const SizedBox(height: 16),
            Text(
              'Coordinates: ${poi.position.latitude.toStringAsFixed(6)}, ${poi.position.longitude.toStringAsFixed(6)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).textTheme.bodySmall?.color?.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

