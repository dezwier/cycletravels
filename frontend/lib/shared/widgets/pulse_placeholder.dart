import 'package:flutter/material.dart';

import '../../theme/map_chrome_theme.dart';

/// Full-size pulsing stand-in for content that has not arrived yet.
///
/// Size comes from the parent. Do not wrap this in a tiny centered icon.
class PulsePlaceholder extends StatefulWidget {
  const PulsePlaceholder({
    super.key,
    this.color,
    this.highlight,
    this.borderRadius,
  }) : _forMap = true;

  /// Mapbox Standard monochrome land, for map tiles and map-sized slots.
  const PulsePlaceholder.map({super.key, this.borderRadius})
    : color = null,
      highlight = null,
      _forMap = true;

  /// Neutral photo-tile pulse for images and cards.
  const PulsePlaceholder.image({super.key, this.borderRadius})
    : color = null,
      highlight = null,
      _forMap = false;

  final Color? color;
  final Color? highlight;
  final BorderRadius? borderRadius;
  final bool _forMap;

  static Color mapColor(Brightness brightness) => brightness == Brightness.dark
      ? MapChromeTheme.mapLandDark
      : MapChromeTheme.mapLand;

  static Color mapHighlight(Brightness brightness) =>
      brightness == Brightness.dark
      ? MapChromeTheme.mapLandDarkPulse
      : MapChromeTheme.mapLandPulse;

  static Color imageColor(Brightness brightness) =>
      brightness == Brightness.dark
      ? MapChromeTheme.imagePlaceholderDark
      : MapChromeTheme.imagePlaceholder;

  static Color imageHighlight(Brightness brightness) =>
      brightness == Brightness.dark
      ? MapChromeTheme.imagePlaceholderDarkPulse
      : MapChromeTheme.imagePlaceholderPulse;

  @override
  State<PulsePlaceholder> createState() => _PulsePlaceholderState();
}

class _PulsePlaceholderState extends State<PulsePlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  late final Animation<double> _t = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOut,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final base =
        widget.color ??
        (widget._forMap
            ? PulsePlaceholder.mapColor(brightness)
            : PulsePlaceholder.imageColor(brightness));
    final highlight =
        widget.highlight ??
        (widget.color != null
            ? Color.lerp(base, Colors.white, 0.14)!
            : widget._forMap
            ? PulsePlaceholder.mapHighlight(brightness)
            : PulsePlaceholder.imageHighlight(brightness));
    Widget child = AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        return ColoredBox(color: Color.lerp(base, highlight, _t.value)!);
      },
    );
    final radius = widget.borderRadius;
    if (radius != null) {
      child = ClipRRect(borderRadius: radius, child: child);
    }
    return child;
  }
}
