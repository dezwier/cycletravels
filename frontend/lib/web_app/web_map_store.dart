import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../features/map/map_ride_info.dart';
import '../shared/services/auth_service.dart';
import '../shared/services/base_api_service.dart';

/// A travel on the web map: one of the rider's stories of kind travel.
class WebTravel {
  const WebTravel({
    required this.id,
    required this.title,
    this.routeColor,
    this.firstAt,
    this.lastAt,
    this.distanceM,
    this.rides = 0,
    this.bounds,
  });

  final String id;
  final String title;
  final String? routeColor;
  final DateTime? firstAt;
  final DateTime? lastAt;
  final double? distanceM;
  final int rides;

  /// [minLng, minLat, maxLng, maxLat] of its rides; null without any.
  final List<double>? bounds;
}

/// Totals over the rides on the map (or one travel's).
class WebTotals {
  const WebTotals({this.rides = 0, this.distanceM = 0, this.elevationM = 0});

  final int rides;
  final double distanceM;
  final double elevationM;
}

/// What the web map shows: the signed-in rider's rides and travels, or, signed
/// out, the example rider's travels (GET /example/*, read-only).
class WebMapStore extends ChangeNotifier {
  WebMapStore() {
    AuthService.loginListenable.addListener(_onLogin);
  }

  bool loading = true;
  String? error;
  Map<String, dynamic> rides = const {'type': 'FeatureCollection', 'features': []};
  List<WebTravel> travels = const [];
  String? travelId;
  MapRideInfo? selected;
  int _loadSeq = 0;

  bool get isExample => !AuthService.isLoggedIn;

  /// The example rider's name, from their travels.
  String? exampleRider;

  String get _prefix => '${BaseApiService.baseUrl}${isExample ? '/example' : ''}';

  List<Map<String, dynamic>> get _features =>
      (rides['features'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();

  WebTravel? get travel {
    for (final t in travels) {
      if (t.id == travelId) return t;
    }
    return null;
  }

  List<double>? get allBounds => _bounds(_features);

  WebTotals get totals {
    var count = 0;
    var distance = 0.0;
    var climb = 0.0;
    for (final f in _features) {
      final props = f['properties'] as Map? ?? const {};
      if (travelId != null && props['story_id'] != travelId) continue;
      count++;
      distance += (props['distance_m'] as num?)?.toDouble() ?? 0;
      climb += (props['elevation_m'] as num?)?.toDouble() ?? 0;
    }
    return WebTotals(rides: count, distanceM: distance, elevationM: climb);
  }

  void _onLogin() {
    travelId = null;
    selected = null;
    load();
  }

  Future<void> load() async {
    final seq = ++_loadSeq;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _getJson('$_prefix/activities/map'),
        _getJson('$_prefix/stories?limit=100'),
      ]);
      if (seq != _loadSeq) return;
      rides = results[0];
      travels = _travels(results[1]);
    } catch (e) {
      if (seq != _loadSeq) return;
      rides = const {'type': 'FeatureCollection', 'features': []};
      travels = const [];
      error = isExample ? 'The example map is not available.' : 'Could not load your rides.';
    }
    loading = false;
    notifyListeners();
  }

  void chooseTravel(String? id) {
    travelId = id;
    if (selected != null && id != null && selected!.storyId != id) selected = null;
    notifyListeners();
  }

  void select(MapRideInfo? ride) {
    selected = ride;
    notifyListeners();
  }

  /// POST /activities/upload: one GPX file or a zip of them.
  Future<Map<String, dynamic>> upload(String filename, Uint8List bytes) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${BaseApiService.baseUrl}/activities/upload?provider=upload'),
    );
    request.headers.addAll(BaseApiService.authHeaders());
    request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final response = await http.Response.fromStream(await request.send());
    final body = _decode(response.body);
    if (response.statusCode != 200) {
      final detail = body['detail'];
      throw Exception(detail is String ? detail : 'Upload failed (${response.statusCode})');
    }
    return body;
  }

  Future<Map<String, dynamic>> _getJson(String url) async {
    final response = await BaseApiService.api.send('GET', url);
    if (response.statusCode != 200) {
      throw Exception('GET $url: ${response.statusCode}');
    }
    return _decode(response.body);
  }

  static Map<String, dynamic> _decode(String body) {
    try {
      final value = jsonDecode(body);
      return value is Map<String, dynamic> ? value : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  List<WebTravel> _travels(Map<String, dynamic> page) {
    final items = (page['items'] as List? ?? const []).whereType<Map>().toList();
    final byTravel = <String, List<Map<String, dynamic>>>{};
    for (final f in _features) {
      final id = (f['properties'] as Map?)?['story_id'];
      if (id is String) byTravel.putIfAbsent(id, () => []).add(f);
    }
    exampleRider = null;
    final out = <WebTravel>[];
    for (final item in items) {
      final id = '${item['id']}';
      final members = byTravel[id] ?? const [];
      final author = item['author'];
      if (author is Map && author['name'] is String) exampleRider ??= author['name'] as String;
      out.add(
        WebTravel(
          id: id,
          title: (item['title'] as String?)?.trim().isNotEmpty == true ? item['title'] as String : 'Travel',
          routeColor: item['route_color'] as String?,
          firstAt: DateTime.tryParse('${item['first_activity_at']}'),
          lastAt: DateTime.tryParse('${item['last_activity_at']}'),
          distanceM: (item['distance_m'] as num?)?.toDouble(),
          rides: members.length,
          bounds: _bounds(members),
        ),
      );
    }
    return out;
  }

  static List<double>? _bounds(Iterable<Map<String, dynamic>> features) {
    var minLng = double.infinity, minLat = double.infinity;
    var maxLng = -double.infinity, maxLat = -double.infinity;
    void visit(Object? coords) {
      if (coords is! List || coords.isEmpty) return;
      if (coords.first is num && coords.length >= 2) {
        final lng = (coords[0] as num).toDouble();
        final lat = (coords[1] as num).toDouble();
        minLng = math.min(minLng, lng);
        maxLng = math.max(maxLng, lng);
        minLat = math.min(minLat, lat);
        maxLat = math.max(maxLat, lat);
        return;
      }
      for (final c in coords) {
        visit(c);
      }
    }

    for (final f in features) {
      visit((f['geometry'] as Map?)?['coordinates']);
    }
    if (!minLng.isFinite) return null;
    return [minLng, minLat, maxLng, maxLat];
  }

  @override
  void dispose() {
    AuthService.loginListenable.removeListener(_onLogin);
    super.dispose();
  }
}
