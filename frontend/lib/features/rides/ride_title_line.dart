import 'package:flutter/material.dart';

import '../../theme/map_chrome_theme.dart';

/// Ride name with an optional tappable collection title after a dot.
/// Stays on a single line; long titles and collection names ellipsize.
class RideTitleLine extends StatelessWidget {
  const RideTitleLine({
    super.key,
    required this.title,
    this.index,
    this.storyTitle,
    this.onStoryTap,
    required this.titleStyle,
  });

  final String title;
  final int? index;
  final String? storyTitle;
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
          Text(' · ', style: subtle),
          Flexible(
            child: GestureDetector(
              onTap: onStoryTap,
              behavior: HitTestBehavior.opaque,
              child: Text(
                collection,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: subtle,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
