import 'package:flutter/material.dart';

import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import 'waypoint_geocode.dart';
import 'waypoint_insert.dart';

/// Compact Start / Via / End list. Each row shows a place name.
class WaypointList extends StatefulWidget {
  const WaypointList({
    super.key,
    required this.waypoints,
    this.selectedIndex,
    this.onTap,
    this.geocode,
  });

  final List<RouteWaypoint> waypoints;
  final int? selectedIndex;
  final ValueChanged<int>? onTap;
  final ReverseGeocodeFn? geocode;

  @override
  State<WaypointList> createState() => _WaypointListState();
}

class _WaypointListState extends State<WaypointList> {
  List<String?> _addresses = const [];
  List<bool> _ready = const [];
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant WaypointList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_samePoints(oldWidget.waypoints, widget.waypoints)) _load();
  }

  bool _samePoints(List<RouteWaypoint> a, List<RouteWaypoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].lat != b[i].lat || a[i].lng != b[i].lng) return false;
      if (a[i].address != b[i].address) return false;
    }
    return true;
  }

  void _load() {
    final generation = ++_generation;
    final points = widget.waypoints;
    _addresses = List<String?>.filled(points.length, null);
    _ready = List<bool>.filled(points.length, false);
    final lookup = widget.geocode ?? reverseGeocodeAddress;
    for (var i = 0; i < points.length; i++) {
      final known = points[i].address?.trim();
      if (known != null && known.isNotEmpty) {
        _addresses[i] = known;
        _ready[i] = true;
        continue;
      }
      final point = points[i];
      lookup(lat: point.lat, lng: point.lng).then((label) {
        if (!mounted || generation != _generation) return;
        if (i >= _addresses.length) return;
        setState(() {
          _ready[i] = true;
          final trimmed = label?.trim();
          _addresses[i] = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = DetailScreenPalette.textColor(context);
    final secondary = DetailScreenPalette.textSecondaryColor(context);
    if (widget.waypoints.isEmpty) {
      return Text(
        'No waypoints',
        style: TextStyle(color: secondary, fontSize: 13),
      );
    }
    return Column(
      children: [
        for (var index = 0; index < widget.waypoints.length; index++)
          Material(
            color: widget.selectedIndex == index
                ? text.withValues(alpha: 0.06)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              onTap: widget.onTap == null ? null : () => widget.onTap!(index),
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 32,
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Center(
                        child: _WaypointBadge(
                          index: index,
                          total: widget.waypoints.length,
                          color: text,
                        ),
                      ),
                    ),
                    Expanded(child: _addressLine(index, text)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _addressLine(int index, Color text) {
    final label = index < _addresses.length ? _addresses[index] : null;
    final ready = index < _ready.length && _ready[index];
    if (!ready) {
      return const SizedBox(
        height: 14,
        child: PulsePlaceholder.image(
          borderRadius: BorderRadius.all(Radius.circular(4)),
        ),
      );
    }
    return Text(
      label ?? '',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: text,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _WaypointBadge extends StatelessWidget {
  const _WaypointBadge({
    required this.index,
    required this.total,
    required this.color,
  });

  final int index;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final number = waypointBadgeLabel(index, total);
    final icon = index <= 0
        ? Icons.flag_rounded
        : (total > 1 && index == total - 1)
        ? Icons.sports_score_rounded
        : null;
    return number != null
        ? Text(
            number,
            style: TextStyle(
              color: color.withValues(alpha: 0.7),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          )
        : Icon(icon ?? Icons.flag_rounded, size: 18, color: color);
  }
}
