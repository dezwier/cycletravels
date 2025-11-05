import 'package:flutter/material.dart';
import '../../features/guides/guide_detail_page.dart';

class GuideCard extends StatelessWidget {
  final Map<String, dynamic> guide;
  final VoidCallback? onDeleted;
  final bool showAuthor;
  final Color? cardColor;
  final EdgeInsetsGeometry? margin;

  const GuideCard({
    super.key,
    required this.guide,
    this.onDeleted,
    this.showAuthor = true,
    this.cardColor,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final author = guide['author'] as Map<String, dynamic>?;
    final authorName = author?['name'] ?? 'Unknown Author';
    final authorImageUrl = author?['image_url'] as String?;
    final title = guide['title'] as String? ?? 'Untitled';
    final summary = guide['summary'] as String?;
    
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = cardColor ?? (isDark ? Colors.grey[900]! : Colors.grey[100]!);

    return Card(
      margin: margin,
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      color: backgroundColor,
      child: InkWell(
        onTap: () {
          final guideId = guide['id'] as String?;
          if (guideId != null) {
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
          }
        },
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                  if (showAuthor) ...[
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (authorImageUrl != null)
                          CircleAvatar(
                            radius: 12,
                            backgroundImage: NetworkImage(authorImageUrl),
                            onBackgroundImageError: (_, __) {},
                          )
                        else
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: isDark 
                                ? Colors.grey[700] 
                                : Colors.grey[300],
                            child: Icon(
                              Icons.person, 
                              size: 14,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        const SizedBox(width: 6),
                        Text(
                          authorName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              if (summary != null && summary.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  summary,
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

