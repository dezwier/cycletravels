import 'package:flutter/material.dart';

import '../../features/rides/ride_title_line.dart';
import '../../features/stories/story_hero_layout.dart';
import 'detail_screen_style.dart';

/// Image banner with title overlay, or a plain title + time subtitle.
class DetailHeroHeader extends StatefulWidget {
  const DetailHeroHeader({
    super.key,
    required this.title,
    this.subtitle = '',
    this.storyTitle,
    this.storyColor,
    this.onStoryTap,
    this.imageUrl,
    this.showOwnerActions = false,
    this.isDeleting = false,
    this.onEdit,
    this.onDelete,
    this.editTooltip = 'Edit travel',
    this.deleteTooltip = 'Delete travel',
  });

  final String title;
  final String subtitle;
  final String? storyTitle;
  final String? storyColor;
  final VoidCallback? onStoryTap;
  final String? imageUrl;
  final bool showOwnerActions;
  final bool isDeleting;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final String editTooltip;
  final String deleteTooltip;

  bool get hasImage {
    final url = imageUrl?.trim() ?? '';
    return url.isNotEmpty;
  }

  @override
  State<DetailHeroHeader> createState() => _DetailHeroHeaderState();
}

class _DetailHeroHeaderState extends State<DetailHeroHeader> {
  bool _actionsVisible = false;

  void _toggleActions({required bool visible}) {
    if (_actionsVisible == visible) return;
    setState(() => _actionsVisible = visible);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hasImage) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final height = StoryHeroLayout.bannerHeight(
            width: constraints.maxWidth,
            hasImage: true,
          );
          return StoryBannerImage(
            imageUrl: widget.imageUrl,
            height: height,
            title: widget.title,
            subtitle: widget.subtitle,
            showOwnerActions: widget.showOwnerActions,
            isDeleting: widget.isDeleting,
            onEdit: widget.onEdit,
            onDelete: widget.onDelete,
            editTooltip: widget.editTooltip,
            deleteTooltip: widget.deleteTooltip,
          );
        },
      );
    }
    return GestureDetector(
      onLongPress: widget.showOwnerActions && !widget.isDeleting
          ? () => _toggleActions(visible: true)
          : null,
      onTap: _actionsVisible ? () => _toggleActions(visible: false) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          StoryHeroLayout.cardEdgeInset,
          16,
          StoryHeroLayout.cardEdgeInset,
          0,
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((widget.storyTitle?.trim() ?? '').isEmpty)
                  Text(
                    widget.title,
                    style: TextStyle(
                      color: DetailScreenPalette.textColor(context),
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  )
                else
                  RideTitleLine(
                    title: widget.title,
                    storyTitle: widget.storyTitle,
                    storyColor: widget.storyColor,
                    onStoryTap: widget.onStoryTap,
                    titleStyle: TextStyle(
                      color: DetailScreenPalette.textColor(context),
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                if (widget.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    widget.subtitle,
                    style: TextStyle(
                      color: DetailScreenPalette.textSecondaryColor(context),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            if (widget.showOwnerActions)
              Positioned(
                top: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: !_actionsVisible || widget.isDeleting,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: _actionsVisible ? 1 : 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          tooltip: widget.editTooltip,
                          onPressed: widget.onEdit,
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 20,
                            color: Colors.red,
                          ),
                          tooltip: widget.deleteTooltip,
                          onPressed: widget.onDelete,
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
