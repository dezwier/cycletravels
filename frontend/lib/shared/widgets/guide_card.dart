import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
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
    // Extract and normalize image_url - handle both null and empty string cases
    final imageUrlRaw = guide['image_url'];
    final imageUrl = (imageUrlRaw != null && 
                      imageUrlRaw.toString().trim().isNotEmpty) 
                      ? imageUrlRaw.toString().trim() 
                      : null;
    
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
        child: SizedBox(
          height: 240,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image or placeholder - takes 2/3 of the card
              Expanded(
                flex: 2,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(8),
                    ),
                  ),
                  child: imageUrl != null
                      ? ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(8),
                          ),
                          child: Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            headers: const {
                              'Accept': 'image/*',
                            },
                            errorBuilder: (context, error, stackTrace) {
                              // Image failed to load, show placeholder
                              if (kDebugMode) {
                                debugPrint('GuideCard image load failed: $imageUrl - $error');
                              }
                              return Container(
                                width: double.infinity,
                                color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                                child: Icon(
                                  Icons.broken_image,
                                  size: 35,
                                  color: isDark ? Colors.grey[600]! : Colors.grey[500]!,
                                ),
                              );
                            },
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              return Container(
                                width: double.infinity,
                                color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                                child: Center(
                                  child: CircularProgressIndicator(
                                    value: loadingProgress.expectedTotalBytes != null
                                        ? loadingProgress.cumulativeBytesLoaded /
                                            loadingProgress.expectedTotalBytes!
                                        : null,
                                    strokeWidth: 2,
                                  ),
                                ),
                              );
                            },
                          ),
                        )
                      : Icon(
                          Icons.image,
                          size: 35,
                          color: isDark ? Colors.grey[600]! : Colors.grey[500]!,
                        ),
                ),
              ),
              // Content - takes 1/3 of the card
              Expanded(
                flex: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (summary != null && summary.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Flexible(
                          child: Text(
                            summary,
                            style: TextStyle(
                              fontSize: 10,
                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      if (showAuthor) ...[
                        const SizedBox(height: 2),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (authorImageUrl != null)
                              CircleAvatar(
                                radius: 8,
                                backgroundImage: NetworkImage(authorImageUrl),
                                onBackgroundImageError: (_, __) {},
                              )
                            else
                              CircleAvatar(
                                radius: 8,
                                backgroundColor: isDark 
                                    ? Colors.grey[700] 
                                    : Colors.grey[300],
                                child: Icon(
                                  Icons.person, 
                                  size: 10,
                                  color: isDark ? Colors.white70 : Colors.black54,
                                ),
                              ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                authorName,
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w500,
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

