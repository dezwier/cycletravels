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
    this.labelMaxLines = 1,
  });

  static const double buttonSize = 54;
  static const double totalWidth = buttonSize + 8;
  static const double _labelGap = 3;
  static const double _labelHeight = 14;
  static const double totalHeight = buttonSize + _labelGap + _labelHeight;

  final VoidCallback onPressed;
  final IconData icon;
  final String label;
  final Object? heroTag;
  final String? tooltip;
  final int labelMaxLines;

  @override
  Widget build(BuildContext context) {
    Widget dial = Material(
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
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        splashColor: MapChromeTheme.cream.withValues(alpha: 0.25),
        highlightColor: MapChromeTheme.cream.withValues(alpha: 0.12),
        child: SizedBox(
          width: buttonSize,
          height: buttonSize,
          child: Icon(icon, size: 28, color: MapChromeTheme.cream),
        ),
      ),
    );

    if (heroTag != null) {
      dial = Hero(tag: heroTag!, child: dial);
    }
    if (tooltip != null) {
      dial = Tooltip(message: tooltip!, child: dial);
    }

    return SizedBox(
      width: labelMaxLines > 1 ? buttonSize + 28 : totalWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          dial,
          const SizedBox(height: _labelGap),
          SizedBox(
            width: labelMaxLines > 1 ? buttonSize + 28 : totalWidth,
            height: labelMaxLines > 1 ? 24 : _labelHeight,
            child: Text(
              label.toUpperCase(),
              maxLines: labelMaxLines,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: MapChromeTheme.cream,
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
      ),
    );
  }
}
