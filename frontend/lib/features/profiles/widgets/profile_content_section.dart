import 'package:flutter/material.dart';
import '../../../core/themes/app_theme.dart';
import '../../../shared/widgets/media_card_shell.dart';
import '../../../shared/widgets/route_card.dart';
import '../../../shared/widgets/guide_card.dart';
import '../../stories/story_overview_card.dart';
import 'profile_section_wrapper.dart';

/// A reusable widget for displaying routes, stories, or guides in a grid
class ProfileContentSection extends StatelessWidget {
  final String title;
  final bool isLoading;
  final List<Map<String, dynamic>> items;
  final IconData emptyIcon;
  final String emptyMessage;
  final Widget Function(BuildContext, Map<String, dynamic>, int) itemBuilder;
  final VoidCallback? onRefresh;

  const ProfileContentSection({
    super.key,
    required this.title,
    required this.isLoading,
    required this.items,
    required this.emptyIcon,
    required this.emptyMessage,
    required this.itemBuilder,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? Colors.grey[900]! : Colors.grey[100]!;
    final textSecondaryColor = isDark ? Colors.white70 : Colors.black54;

    Widget content;
    if (isLoading) {
      content = const Center(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: CircularProgressIndicator(color: AppTheme.darkGreen),
        ),
      );
    } else if (items.isEmpty) {
      content = Card(
        elevation: 2,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        color: cardColor,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Center(
            child: Column(
              children: [
                Icon(emptyIcon, size: 28, color: textSecondaryColor),
                const SizedBox(height: 4),
                Text(
                  emptyMessage,
                  style: TextStyle(fontSize: 13, color: textSecondaryColor),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      content = GridView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: MediaCardShell.profileAspectRatio,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) =>
            itemBuilder(context, items[index], index),
      );
    }

    return ProfileSectionWrapper(title: title, child: content);
  }
}

/// Specific widget for Routes section
class ProfileRoutesSection extends StatelessWidget {
  final bool isLoading;
  final List<Map<String, dynamic>> routes;
  final VoidCallback? onDeleted;
  final Color cardColor;

  const ProfileRoutesSection({
    super.key,
    required this.isLoading,
    required this.routes,
    this.onDeleted,
    required this.cardColor,
  });

  @override
  Widget build(BuildContext context) {
    return ProfileContentSection(
      title: 'Routes',
      isLoading: isLoading,
      items: routes,
      emptyIcon: Icons.route,
      emptyMessage: 'No routes yet',
      itemBuilder: (context, route, index) {
        return RouteCard(
          route: route,
          onDeleted: onDeleted,
          showAuthor: false,
          cardColor: cardColor,
        );
      },
    );
  }
}

/// Specific widget for Stories section
class ProfileStoriesSection extends StatelessWidget {
  final bool isLoading;
  final List<Map<String, dynamic>> stories;
  final VoidCallback? onDeleted;
  final Color cardColor;

  const ProfileStoriesSection({
    super.key,
    required this.isLoading,
    required this.stories,
    this.onDeleted,
    required this.cardColor,
  });

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (isLoading) {
      content = const Center(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: CircularProgressIndicator(color: AppTheme.darkGreen),
        ),
      );
    } else if (stories.isEmpty) {
      content = Card(
        elevation: 2,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        color: cardColor,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.book, size: 28, color: Colors.grey),
                SizedBox(height: 4),
                Text(
                  'No stories yet',
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      content = ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: stories.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          return StoryOverviewCard(
            story: stories[index],
            onDeleted: onDeleted,
            cardColor: cardColor,
          );
        },
      );
    }

    return ProfileSectionWrapper(title: 'Stories', child: content);
  }
}

/// Specific widget for Guides section
class ProfileGuidesSection extends StatelessWidget {
  final bool isLoading;
  final List<Map<String, dynamic>> guides;
  final VoidCallback? onDeleted;
  final Color cardColor;

  const ProfileGuidesSection({
    super.key,
    required this.isLoading,
    required this.guides,
    this.onDeleted,
    required this.cardColor,
  });

  @override
  Widget build(BuildContext context) {
    return ProfileContentSection(
      title: 'Guides',
      isLoading: isLoading,
      items: guides,
      emptyIcon: Icons.explore,
      emptyMessage: 'No guides yet',
      itemBuilder: (context, guide, index) {
        return GuideCard(
          guide: guide,
          onDeleted: onDeleted,
          showAuthor: false,
          cardColor: cardColor,
        );
      },
    );
  }
}
