import 'package:flutter/material.dart';

import '../../theme/map_chrome_theme.dart';
import '../map/ride_line_style.dart';

/// Ride name with an optional tappable travel badge.
/// Stays on a single line; long titles and travel names ellipsize.
class RideTitleLine extends StatelessWidget {
  const RideTitleLine({
    super.key,
    required this.title,
    this.index,
    this.storyTitle,
    this.storyColor,
    this.onStoryTap,
    required this.titleStyle,
  });

  final String title;
  final int? index;
  final String? storyTitle;
  final String? storyColor;
  final VoidCallback? onStoryTap;
  final TextStyle titleStyle;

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
    return Row(
      children: [
        if (index != null) ...[
          Text('$index.', style: subtle),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: titleStyle,
          ),
        ),
        if (collection.isNotEmpty) ...[
          const SizedBox(width: 8),
          Flexible(
            child: _TravelBadge(
              label: collection,
              color: RideLineStyle.parse(storyColor),
              fontSize: (titleSize - 3).clamp(11, 16),
              onTap: onStoryTap,
            ),
          ),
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
