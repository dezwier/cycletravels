import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        cardColor ?? (isDark ? Colors.grey[900]! : Colors.grey[100]!);
    final placeholderColor = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final iconColor = isDark ? Colors.grey[600]! : Colors.grey[500]!;
    final summaryText = summary;

    return Material(
      color: backgroundColor,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: placeholderColor),
                  if (imageUrl != null)
                    Positioned.fill(
                      child: Image.network(
                        imageUrl!,
                        fit: BoxFit.cover,
                        alignment: Alignment.center,
                        headers: const {'Accept': 'image/*'},
                        errorBuilder: (context, error, stackTrace) {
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
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Center(
                            child: CircularProgressIndicator(
                              value: loadingProgress.expectedTotalBytes != null
                                  ? loadingProgress.cumulativeBytesLoaded /
                                        loadingProgress.expectedTotalBytes!
                                  : null,
                              strokeWidth: 2,
                            ),
                          );
                        },
                      ),
                    )
                  else
                    Center(
                      child: Icon(placeholderIcon, size: 35, color: iconColor),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 1,
              child: ColoredBox(
                color: backgroundColor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10.0,
                    vertical: 8.0,
                  ),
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
                      if (summaryText != null && summaryText.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Flexible(
                          child: Text(
                            summaryText,
                            style: TextStyle(
                              fontSize: 10,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      if (footer != null) ...[
                        const SizedBox(height: 2),
                        footer!,
                      ],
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

class MediaCardAuthorFooter extends StatelessWidget {
  const MediaCardAuthorFooter({super.key, required this.name, this.imageUrl});

  final String name;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (imageUrl != null)
          CircleAvatar(
            radius: 8,
            backgroundImage: NetworkImage(imageUrl!),
            onBackgroundImageError: (_, __) {},
          )
        else
          CircleAvatar(
            radius: 8,
            backgroundColor: isDark ? Colors.grey[700] : Colors.grey[300],
            child: Icon(
              Icons.person,
              size: 10,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            name,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
