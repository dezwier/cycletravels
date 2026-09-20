import 'package:flutter/material.dart';

import '../../theme/map_chrome_theme.dart';

/// Ride name with an optional tappable collection title after a dot.
class RideTitleLine extends StatelessWidget {
  const RideTitleLine({
    super.key,
    required this.title,
    this.storyTitle,
    this.onStoryTap,
    required this.titleStyle,
    this.maxLines = 2,
  });

  final String title;
  final String? storyTitle;
  final VoidCallback? onStoryTap;
  final TextStyle titleStyle;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final collection = storyTitle?.trim() ?? '';
    final subtle = titleStyle.copyWith(
      fontWeight: FontWeight.w500,
      color: (titleStyle.color ?? MapChromeTheme.brownText).withValues(
        alpha: 0.48,
      ),
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: title, style: titleStyle),
          if (collection.isNotEmpty) ...[
            TextSpan(text: ' · ', style: subtle),
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: GestureDetector(
                onTap: onStoryTap,
                behavior: HitTestBehavior.opaque,
                child: Text(collection, style: subtle),
              ),
            ),
          ],
        ],
      ),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
