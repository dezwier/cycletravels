import 'package:flutter/material.dart';

import '../../theme/map_chrome_theme.dart';
import '../map/ride_line_style.dart';

/// Ride name with an optional tappable travel badge.
///
/// List cards pass [ellipsisAfter] to clip on one line. The ride screen omits
/// it so the title wraps.
class RideTitleLine extends StatelessWidget {
  const RideTitleLine({
    super.key,
    required this.title,
    this.index,
    this.storyTitle,
    this.storyColor,
    this.onStoryTap,
    this.ellipsisAfter,
    this.badgeFontSize,
    required this.titleStyle,
  });

  final String title;
  final int? index;
  final String? storyTitle;
  final String? storyColor;
  final VoidCallback? onStoryTap;

  /// When set, the title is shown in full until this many characters, then
  /// ellipsized. Shorter titles are not ellipsized to fit the row.
  final int? ellipsisAfter;

  /// Travel badge size. Defaults to a step below [titleStyle].
  final double? badgeFontSize;

  final TextStyle titleStyle;

  static String clip(String title, int limit) {
    final text = title.trim();
    final graphemes = text.characters;
    if (graphemes.length <= limit) return text;
    return '${graphemes.take(limit)}…';
  }

  @override
  Widget build(BuildContext context) {
    final collection = storyTitle?.trim() ?? '';
    final subtle = titleStyle.copyWith(
      fontWeight: FontWeight.w500,
      color: (titleStyle.color ?? MapChromeTheme.brownText).withValues(
        alpha: 0.48,
      ),
    );
    final titleSize = titleStyle.fontSize ?? 16;
    final limit = ellipsisAfter;
    final wrap = limit == null;
    final shown = wrap ? title : RideTitleLine.clip(title, limit);
    final titleText = Text(
      shown,
      maxLines: wrap ? null : 1,
      softWrap: wrap,
      overflow: wrap ? TextOverflow.visible : TextOverflow.ellipsis,
      style: titleStyle,
    );
    final badge = collection.isEmpty
        ? null
        : _TravelBadge(
            label: collection,
            color: RideLineStyle.parse(storyColor),
            fontSize: badgeFontSize ?? (titleSize - 3).clamp(11, 16),
            onTap: onStoryTap,
          );
    final titleSlot = wrap ? Flexible(child: titleText) : titleText;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (index != null) ...[
          Text('$index.', style: subtle),
          const SizedBox(width: 6),
        ],
        titleSlot,
        if (badge != null) ...[
          const SizedBox(width: 8),
          Flexible(child: badge),
        ],
      ],
    );
  }
}

class _TravelBadge extends StatelessWidget {
  const _TravelBadge({
    required this.label,
    required this.color,
    required this.fontSize,
    this.onTap,
  });

  final String label;
  final Color color;
  final double fontSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color.withValues(alpha: 0.78),
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }
}
