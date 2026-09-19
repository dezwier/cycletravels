import 'package:flutter/material.dart';

import '../theme/map_chrome_decorations.dart';
import '../theme/map_chrome_theme.dart';
import 'map_chrome_insets.dart';

/// Dark pastel-green bottom entry points: Rides, Routes, Stories, Guides.
class MapBottomChrome extends StatelessWidget {
  const MapBottomChrome({
    super.key,
    required this.onOpenRides,
    required this.onOpenRoutes,
    required this.onOpenStories,
    required this.onOpenGuides,
  });

  final VoidCallback onOpenRides;
  final VoidCallback onOpenRoutes;
  final VoidCallback onOpenStories;
  final VoidCallback onOpenGuides;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.5),
                      Colors.black.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                MapChromeInsets.bottomBarSidePad,
                0,
                MapChromeInsets.bottomBarSidePad,
                2,
              ),
              child: SizedBox(
                height: MapChromeInsets.bottomRowHeight - 2,
                child: DecoratedBox(
                  decoration: MapChromeDecorations.leatherPanel(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: _NavItem(
                            label: 'RIDES',
                            icon: Icons.directions_bike,
                            onTap: onOpenRides,
                          ),
                        ),
                        const _NavSeparator(),
                        Expanded(
                          child: _NavItem(
                            label: 'ROUTES',
                            icon: Icons.route,
                            onTap: onOpenRoutes,
                          ),
                        ),
                        const _NavSeparator(),
                        Expanded(
                          child: _NavItem(
                            label: 'STORIES',
                            icon: Icons.auto_stories,
                            onTap: onOpenStories,
                          ),
                        ),
                        const _NavSeparator(),
                        Expanded(
                          child: _NavItem(
                            label: 'GUIDES',
                            icon: Icons.explore,
                            onTap: onOpenGuides,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavSeparator extends StatelessWidget {
  const _NavSeparator();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 8,
      child: Center(
        child: SizedBox(
          width: 2.5,
          height: 26,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(1.25)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00B5D0C3),
                  Color(0x99B5D0C3),
                  Color(0x8A8FB3A2),
                  Color(0x99B5D0C3),
                  Color(0x00B5D0C3),
                ],
                stops: [0.0, 0.22, 0.5, 0.78, 1.0],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (v) => setState(() => _pressed = v),
        borderRadius: BorderRadius.circular(12),
        splashColor: MapChromeTheme.parchment.withValues(alpha: 0.25),
        highlightColor: MapChromeTheme.parchment.withValues(alpha: 0.15),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: _pressed
                ? MapChromeDecorations.parchmentPanel(
                    borderRadius: BorderRadius.circular(8),
                  )
                : null,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: MapChromeInsets.bottomIconSize,
                  height: MapChromeInsets.bottomIconSize,
                  child: Icon(
                    widget.icon,
                    size: MapChromeInsets.bottomIconGlyphSize,
                    color: _pressed
                        ? MapChromeTheme.brownText
                        : MapChromeTheme.cream,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _pressed
                        ? MapChromeTheme.brownText
                        : MapChromeTheme.mutedGold,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    fontFamily: MapChromeTheme.serifFont,
                    letterSpacing: 0.4,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
