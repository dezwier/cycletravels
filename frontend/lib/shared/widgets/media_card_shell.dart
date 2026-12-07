import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';
import '../../theme/map_chrome_theme.dart';
import '../cache/app_cache.dart';
import 'app_card.dart';

/// Opaque image tile used by profile and catalog grids.
class MediaCardShell extends StatelessWidget {
  const MediaCardShell({
    super.key,
    required this.onTap,
    required this.title,
    required this.placeholderIcon,
    this.imageUrl,
    this.summary,
    this.footer,
    this.cardColor,
  });

  final VoidCallback onTap;
  final String title;
  final IconData placeholderIcon;
  final String? imageUrl;
  final String? summary;
  final Widget? footer;
  final Color? cardColor;

  /// Taller cells so title, summary, and author all fit without crowding.
  static const catalogAspectRatio = 0.86;

  /// Profile tiles omit the author row, so they stay square.
  static const profileAspectRatio = 1.0;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = cardColor ?? AppTheme.cardFill(context);
    final placeholderColor = MapChromeTheme.imagePlaceholderFor(
      isDark ? Brightness.dark : Brightness.light,
    );
    final iconColor = isDark ? Colors.grey[600]! : Colors.grey[500]!;
    final summaryText = summary;

    return AppCard(
      color: backgroundColor,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color: placeholderColor,
                child: imageUrl != null
                    ? AppCachedImage(
                        imageUrl: imageUrl!,
                        fit: BoxFit.cover,
                        alignment: Alignment.center,
                        errorWidget: (context, url, error) {
                          if (kDebugMode) {
                            debugPrint(
                              'MediaCard image load failed: $imageUrl - $error',
                            );
                          }
                          return Center(
                            child: Icon(
                              Icons.broken_image,
                              size: 35,
                              color: iconColor,
                            ),
                          );
                        },
                      )
                    : Center(
                        child: Icon(
                          placeholderIcon,
                          size: 35,
                          color: iconColor,
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (summaryText != null && summaryText.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      summaryText,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.25,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (footer != null) ...[const SizedBox(height: 6), footer!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MediaCardAuthorFooter extends StatelessWidget {
  const MediaCardAuthorFooter({super.key, required this.name, this.imageUrl});

  final String name;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? Colors.white70 : Colors.black54;
    return Row(
      children: [
        if (imageUrl != null)
          CircleAvatar(
            radius: 10,
            backgroundImage: CachedNetworkImageProvider(
              imageUrl!,
              cacheManager: AppCache.instance.images,
            ),
            onBackgroundImageError: (_, __) {},
          )
        else
          CircleAvatar(
            radius: 10,
            backgroundColor: isDark ? Colors.grey[700] : Colors.grey[300],
            child: Icon(Icons.person, size: 12, color: muted),
          ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            name,
            style: TextStyle(
              fontSize: 12,
              height: 1.2,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
