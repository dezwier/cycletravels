import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';
import '../../theme/map_chrome_theme.dart';
import 'app_card.dart';

/// Colors shared by travel and ride/route detail screens.
abstract final class DetailScreenPalette {
  static Color cardColor(BuildContext context) => AppTheme.cardFill(context);

  static Color textColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : Colors.black87;
  }

  static Color textSecondaryColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? Colors.white70
        : Colors.black54;
  }
}

/// Elevation / surface chrome. Theme colors for ride/route detail and the
/// builder sheet; parchment remains for map overlays that still use it.
class DetailChartStyle {
  const DetailChartStyle({
    required this.emptyFill,
    required this.emptyText,
    required this.title,
    required this.grid,
    required this.gridSoft,
    required this.accent,
    required this.fillTop,
    required this.fillBottom,
    required this.markerFill,
    required this.axis,
    required this.cardFill,
    required this.cardBorder,
    required this.legend,
    required this.legendValue,
    this.strokeWidth = 2.4,
  });

  final Color emptyFill;
  final Color emptyText;
  final Color title;
  final Color grid;
  final Color gridSoft;
  final Color accent;
  final Color fillTop;
  final Color fillBottom;
  final Color markerFill;
  final Color axis;
  final Color cardFill;
  final Color cardBorder;
  final Color legend;
  final Color legendValue;
  final double strokeWidth;

  static const parchment = DetailChartStyle(
    emptyFill: Color(0x59C5D6CC),
    emptyText: MapChromeTheme.labelMuted,
    title: MapChromeTheme.leather,
    grid: Color(0xD9C5D6CC),
    gridSoft: Color(0x8CC5D6CC),
    accent: MapChromeTheme.leather,
    fillTop: Color(0x47355348),
    fillBottom: Color(0x0D355348),
    markerFill: MapChromeTheme.creamCard,
    axis: MapChromeTheme.labelMuted,
    cardFill: Color(0x0D355348),
    cardBorder: MapChromeTheme.parchmentEdge,
    legend: MapChromeTheme.brownText,
    legendValue: MapChromeTheme.leather,
    strokeWidth: 2.4,
  );

  factory DetailChartStyle.theme(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final card = DetailScreenPalette.cardColor(context);
    return DetailChartStyle(
      emptyFill: card,
      emptyText: onSurface.withValues(alpha: 0.6),
      title: onSurface,
      grid: onSurface.withValues(alpha: 0.12),
      gridSoft: onSurface.withValues(alpha: 0.08),
      accent: onSurface.withValues(alpha: 0.72),
      fillTop: onSurface.withValues(alpha: 0.12),
      fillBottom: onSurface.withValues(alpha: 0.03),
      markerFill: AppTheme.cardFill(context),
      axis: onSurface.withValues(alpha: 0.55),
      cardFill: card,
      cardBorder: onSurface.withValues(alpha: 0.08),
      legend: onSurface,
      legendValue: onSurface,
      strokeWidth: 1.7,
    );
  }
}

class DetailMapCard extends StatelessWidget {
  const DetailMapCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
  }
}

/// Map-style card with optional section title, used for elevation / surface / waypoints.
class DetailSectionCard extends StatelessWidget {
  const DetailSectionCard({
    super.key,
    required this.child,
    this.title,
    this.titleInfo = const [],
  });

  final Widget child;
  final String? title;

  /// Extra spans after [title], shown in a quieter color.
  final List<InlineSpan> titleInfo;

  static const padding = EdgeInsets.fromLTRB(12, 10, 12, 12);
  static const titleGap = 8.0;
  static const titleHeight = 20.0;

  /// Vertical space between stacked stats, map, elevation, and section cards.
  static const double gap = 12;

  /// Title, gap, and card padding around a fixed-height child.
  static double chromeHeight({bool hasTitle = true}) {
    const vertical = 10.0 + 12.0;
    return hasTitle ? vertical + titleHeight + titleGap : vertical;
  }

  @override
  Widget build(BuildContext context) {
    return DetailMapCard(
      padding: padding,
      child: title == null
          ? child
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                DetailSectionTitle(text: title!, info: titleInfo),
                const SizedBox(height: titleGap),
                child,
              ],
            ),
    );
  }
}

class DetailSectionTitle extends StatelessWidget {
  const DetailSectionTitle({
    super.key,
    required this.text,
    this.info = const [],
  });

  final String text;
  final List<InlineSpan> info;

  @override
  Widget build(BuildContext context) {
    final primary = TextStyle(
      color: DetailScreenPalette.textColor(context),
      fontSize: 15,
      fontWeight: FontWeight.w700,
    );
    if (info.isEmpty) return Text(text, style: primary);
    final mutedColor = DetailScreenPalette.textSecondaryColor(context);
    final muted = primary.copyWith(
      color: mutedColor,
      fontWeight: FontWeight.w500,
    );
    return IconTheme(
      data: IconThemeData(color: mutedColor, size: 14),
      child: Text.rich(
        TextSpan(
          style: primary,
          children: [
            TextSpan(text: text),
            TextSpan(text: ' · ', style: muted),
            for (final span in info) _muted(span, muted),
          ],
        ),
      ),
    );
  }

  InlineSpan _muted(InlineSpan span, TextStyle muted) {
    if (span is! TextSpan) return span;
    return TextSpan(
      text: span.text,
      style: span.style ?? muted,
      children: span.children?.map((child) => _muted(child, muted)).toList(),
    );
  }
}
