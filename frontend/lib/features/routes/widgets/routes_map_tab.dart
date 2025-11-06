import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';

class RoutesMapTab extends StatefulWidget {
  const RoutesMapTab({super.key});

  @override
  State<RoutesMapTab> createState() => _RoutesMapTabState();
}

class _RoutesMapTabState extends State<RoutesMapTab> {
  final MapController _mapController = MapController();
  final double _initialZoom = 4.0;
  final LatLng _initialCenter = const LatLng(51.0, 4.0); // Default to Belgium/Netherlands area

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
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
      body: FlutterMap(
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
        ],
      ),
    );
  }
}

