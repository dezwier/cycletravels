import 'package:flutter/material.dart';

/// Spacing reserved for floating map chrome so map overlays clear it.
class MapChromeInsets {
  MapChromeInsets._();

  static const double topRowHeight = 84;
  static const double bottomIconSize = 40;
  static const double bottomRowHeight = 78;
  static const double fabChromeGap = 20;
  static const double bottomBarSidePad = 16;

  static double profileHudBottom(BuildContext context) =>
      MediaQuery.paddingOf(context).top + topRowHeight;

  static double bottom(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + bottomRowHeight;

  static double fabBottom(BuildContext context) =>
      bottom(context) + fabChromeGap;

  /// Same inset as the HUD from the screen edge; used for scale-to-bar gap
  /// and scale-to-edge margin.
  static double get scaleBarGap => bottomBarSidePad;

  static double scaleBarBottom(BuildContext context) =>
      bottom(context) + scaleBarGap;

  static double get scaleBarLeft => scaleBarGap;
}
