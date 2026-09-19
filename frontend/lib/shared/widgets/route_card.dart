import 'package:flutter/material.dart';

import '../../features/routes/route_detail_page.dart';
import 'media_card_shell.dart';

class RouteCard extends StatelessWidget {
  final Map<String, dynamic> route;
  final VoidCallback? onDeleted;
  final bool showAuthor;
  final Color? cardColor;

  const RouteCard({
    super.key,
    required this.route,
    this.onDeleted,
    this.showAuthor = true,
    this.cardColor,
  });

  @override
  Widget build(BuildContext context) {
    final author = route['author'] as Map<String, dynamic>?;
    final imageUrlRaw = route['image_url'];
    final imageUrl =
        (imageUrlRaw != null && imageUrlRaw.toString().trim().isNotEmpty)
        ? imageUrlRaw.toString().trim()
        : null;

    return MediaCardShell(
      cardColor: cardColor,
      onTap: () {
        final routeId = route['id'] as String?;
        if (routeId == null) return;
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => RouteDetailPage(
            routeId: routeId,
            initialRouteData: route,
            onDeleted: onDeleted,
          ),
        );
      },
      title: route['title'] as String? ?? 'Untitled',
      summary: route['summary'] as String?,
      imageUrl: imageUrl,
      placeholderIcon: Icons.route,
      footer: showAuthor
          ? MediaCardAuthorFooter(
              name: author?['name'] as String? ?? 'Unknown Author',
              imageUrl: author?['image_url'] as String?,
            )
          : null,
    );
  }
}
