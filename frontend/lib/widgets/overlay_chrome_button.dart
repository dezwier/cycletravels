import 'package:flutter/material.dart';

import '../theme/map_chrome_theme.dart';

/// Circular overlay action with a small caption under the dial.
class OverlayChromeButton extends StatelessWidget {
  const OverlayChromeButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.heroTag,
    this.tooltip,
  });

  static const double buttonSize = 54;
  static const double _labelGap = 3;
  static const double _labelHeight = 14;
  static const double totalHeight = buttonSize + _labelGap + _labelHeight;

  final VoidCallback onPressed;
  final IconData icon;
  final String label;
  final Object? heroTag;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    Widget dial = Material(
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.45),
      shape: CircleBorder(
        side: BorderSide(
          color: MapChromeTheme.brassRim.withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      color: MapChromeTheme.cream.withValues(alpha: 0.94),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        splashColor: MapChromeTheme.parchment.withValues(alpha: 0.35),
        highlightColor: MapChromeTheme.parchment.withValues(alpha: 0.2),
        child: SizedBox(
          width: buttonSize,
          height: buttonSize,
          child: Icon(icon, size: 28, color: MapChromeTheme.brownText),
        ),
      ),
    );

    if (heroTag != null) {
      dial = Hero(tag: heroTag!, child: dial);
    }
    if (tooltip != null) {
      dial = Tooltip(message: tooltip!, child: dial);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        dial,
        const SizedBox(height: _labelGap),
        SizedBox(
          width: buttonSize + 8,
          height: _labelHeight,
          child: Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: MapChromeTheme.mutedGold,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFamily: MapChromeTheme.serifFont,
              letterSpacing: 0.45,
              height: 1.1,
              shadows: [Shadow(blurRadius: 5, color: Color(0xA6000000))],
            ),
          ),
        ),
      ],
    );
  }
}
