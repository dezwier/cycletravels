import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shell/map_chrome_insets.dart';
import '../widgets/chrome_fab.dart';
import 'map_user_hud.dart';

/// Status bar over the main map. The top fade is dark even in light theme,
/// so those icons stay white until a light overlay covers the map.
SystemUiOverlayStyle mapShellSystemUi({
  required bool darkTheme,
  required bool mapChromeVisible,
}) {
  final lightStatusIcons = darkTheme || mapChromeVisible;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: lightStatusIcons
        ? Brightness.light
        : Brightness.dark,
    statusBarBrightness: lightStatusIcons ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: darkTheme
        ? Brightness.light
        : Brightness.dark,
  );
}

/// Top map scrim under the profile HUD.
class MapTopFade extends StatelessWidget {
  const MapTopFade({super.key});

  static const double fadeExtension = 48;

  static double height(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      MapChromeInsets.topRowHeight +
      fadeExtension;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: height(context),
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.88),
                Colors.black.withValues(alpha: 0.58),
                Colors.black.withValues(alpha: 0.25),
                Colors.black.withValues(alpha: 0.0),
              ],
              stops: const [0.0, 0.32, 0.68, 1.0],
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating top controls: profile HUD + community button.
class MapTopChrome extends StatelessWidget {
  const MapTopChrome({
    super.key,
    required this.onOpenProfile,
    required this.onOpenCommunity,
    this.profile,
    this.visible = true,
  });

  final VoidCallback onOpenProfile;
  final VoidCallback onOpenCommunity;
  final Map<String, dynamic>? profile;

  /// When false, stay in the tree (so the HUD avatar is not remounted) but
  /// do not paint. IgnorePointer lets overlay UI receive taps.
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: Opacity(
          opacity: visible ? 1 : 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                height: MapChromeInsets.topRowHeight,
                child: Row(
                  children: [
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: MapUserHud(
                          onTap: onOpenProfile,
                          profile: profile,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ChromeFab(
                      tooltip: 'Community',
                      heroTag: 'map_community',
                      onPressed: onOpenCommunity,
                      child: const Icon(Icons.people),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
