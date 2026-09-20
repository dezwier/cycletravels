import 'package:flutter/material.dart';

import '../../features/stories/story_detail_page.dart';
import 'media_card_shell.dart';

class StoryCard extends StatelessWidget {
  final Map<String, dynamic> story;
  final VoidCallback? onDeleted;
  final bool showAuthor;
  final Color? cardColor;
  final VoidCallback? onSelect;

  const StoryCard({
    super.key,
    required this.story,
    this.onDeleted,
    this.showAuthor = true,
    this.cardColor,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final author = story['author'] as Map<String, dynamic>?;
    final imageUrlRaw = story['image_url'];
    final imageUrl =
        (imageUrlRaw != null && imageUrlRaw.toString().trim().isNotEmpty)
        ? imageUrlRaw.toString().trim()
        : null;

    return MediaCardShell(
      cardColor: cardColor,
      onTap: () {
        if (onSelect != null) {
          onSelect!();
          return;
        }
        final storyId = story['id'] as String?;
        if (storyId == null) return;
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => StoryDetailPage(
            storyId: storyId,
            initialStoryData: story,
            onDeleted: onDeleted,
          ),
        );
      },
      title: story['title'] as String? ?? 'Untitled',
      summary: story['summary'] as String?,
      imageUrl: imageUrl,
      placeholderIcon: Icons.image,
      footer: showAuthor
          ? MediaCardAuthorFooter(
              name: author?['name'] as String? ?? 'Unknown Author',
              imageUrl: author?['image_url'] as String?,
            )
          : null,
    );
  }
}
