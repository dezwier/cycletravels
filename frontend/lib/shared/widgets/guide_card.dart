import 'package:flutter/material.dart';

import '../../features/guides/guide_detail_page.dart';
import 'media_card_shell.dart';

class GuideCard extends StatelessWidget {
  final Map<String, dynamic> guide;
  final VoidCallback? onDeleted;
  final bool showAuthor;
  final Color? cardColor;

  const GuideCard({
    super.key,
    required this.guide,
    this.onDeleted,
    this.showAuthor = true,
    this.cardColor,
  });

  @override
  Widget build(BuildContext context) {
    final author = guide['author'] as Map<String, dynamic>?;
    final imageUrlRaw = guide['image_url'];
    final imageUrl =
        (imageUrlRaw != null && imageUrlRaw.toString().trim().isNotEmpty)
        ? imageUrlRaw.toString().trim()
        : null;

    return MediaCardShell(
      cardColor: cardColor,
      onTap: () {
        final guideId = guide['id'] as String?;
        if (guideId == null) return;
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => GuideDetailPage(
            guideId: guideId,
            initialGuideData: guide,
            onDeleted: onDeleted,
          ),
        );
      },
      title: guide['title'] as String? ?? 'Untitled',
      summary: guide['summary'] as String?,
      imageUrl: imageUrl,
      placeholderIcon: Icons.image,
      footer: showAuthor
          ? MediaCardAuthorFooter(
              name: author?['name'] as String? ?? 'Unknown Author',
              avatar: author?['avatar'] as String?,
              avatarSeed: author?['id'] ?? '',
            )
          : null,
    );
  }
}
