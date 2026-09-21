import 'package:flutter/material.dart';

import '../../theme/map_chrome_theme.dart';

/// In-place delete control anchored to a selected waypoint on the map.
class RouteBuilderWaypointDelete extends StatelessWidget {
  const RouteBuilderWaypointDelete({
    super.key,
    required this.anchor,
    required this.onPressed,
  });

  final Offset anchor;
  final VoidCallback onPressed;

  static const double size = 28;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: anchor.dx + 8,
      top: anchor.dy - size - 4,
      child: Material(
        elevation: 4,
        shadowColor: Colors.black.withValues(alpha: 0.45),
        shape: CircleBorder(
          side: BorderSide(
            color: MapChromeTheme.chromeBorder,
            width: 1.5,
          ),
        ),
        color: MapChromeTheme.accent.withValues(alpha: 0.96),
        clipBehavior: Clip.antiAlias,
        child: Tooltip(
          message: 'Remove waypoint',
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: const SizedBox(
              width: size,
              height: size,
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: MapChromeTheme.cream,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
