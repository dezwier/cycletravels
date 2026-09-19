import 'package:latlong2/latlong.dart';

class OsmPoi {
  final String id;
  final LatLng position;
  final String name;
  final String? category;
  final String? type; // e.g., 'cafe', 'restaurant', 'bike_shop'
  final Map<String, dynamic>? tags;

  OsmPoi({
    required this.id,
    required this.position,
    required this.name,
    this.category,
    this.type,
    this.tags,
  });

  factory OsmPoi.fromJson(Map<String, dynamic> json) {
    final lat = (json['lat'] as num).toDouble();
    final lon = (json['lon'] as num).toDouble();
    final tags = json['tags'] as Map<String, dynamic>? ?? {};
    
    // Extract name from tags
    final name = tags['name'] as String? ?? 
                 tags['name:en'] as String? ?? 
                 'Unnamed';
    
    // Determine type/category
    String? type;
    String? category;
    
    if (tags.containsKey('amenity')) {
      category = 'amenity';
      type = tags['amenity'] as String?;
    } else if (tags.containsKey('shop')) {
      category = 'shop';
      type = tags['shop'] as String?;
    } else if (tags.containsKey('tourism')) {
      category = 'tourism';
      type = tags['tourism'] as String?;
    } else if (tags.containsKey('leisure')) {
      category = 'leisure';
      type = tags['leisure'] as String?;
    }

    return OsmPoi(
      id: json['id'].toString(),
      position: LatLng(lat, lon),
      name: name,
      category: category,
      type: type,
      tags: tags,
    );
  }
}



