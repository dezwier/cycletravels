import 'package:flutter/material.dart';

import '../../../shared/widgets/app_card.dart';
import '../../stories/story_overview_card.dart';
import 'profile_section_wrapper.dart';

/// Travels shown on a profile.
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
    if (stories.isEmpty && isLoading) {
      content = const SizedBox(height: 8);
    } else if (stories.isEmpty) {
      content = AppCard(
        color: cardColor,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.book, size: 28, color: Colors.grey),
                SizedBox(height: 4),
                Text(
                  'No travels yet',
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

    return ProfileSectionWrapper(title: 'Travels', child: content);
  }
}
