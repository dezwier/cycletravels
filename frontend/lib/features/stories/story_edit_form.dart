import 'package:flutter/material.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/article_editor.dart';
import '../map/ride_line_style.dart';
import 'story_route_color_picker.dart';
import 'story_title.dart';

class StoryEditForm extends StatefulWidget {
  final String storyId;
  final Map<String, dynamic> story;
  final Function(Map<String, dynamic>) onSaved;
  final Function(String) onError;

  const StoryEditForm({
    super.key,
    required this.storyId,
    required this.story,
    required this.onSaved,
    required this.onError,
  });

  @override
  State<StoryEditForm> createState() => _StoryEditFormState();
}

class _StoryEditFormState extends State<StoryEditForm> {
  late String _routeColor;

  @override
  void initState() {
    super.initState();
    final existingColor = (widget.story['route_color'] as String?)?.trim();
    _routeColor = (existingColor != null && existingColor.isNotEmpty)
        ? existingColor.toUpperCase()
        : RideLineStyle.defaultColorHex;
  }

  @override
  Widget build(BuildContext context) {
    return ArticleEditor(
      heading: widget.story['kind'] == 'planned'
          ? 'Edit Planned Travel'
          : 'Edit Travel',
      actionLabel: 'Save',
      titleHint: 'Enter travel title...',
      contentHint: 'Write your travel in Markdown format...',
      initialTitle: storyTitleCase(
        (widget.story['title'] as String? ?? '').trim(),
      ),
      // Without trailing newlines and whitespace.
      initialSummary: (widget.story['summary'] as String? ?? '').replaceAll(
        RegExp(r'\s+$'),
        '',
      ),
      initialText: widget.story['text'] as String? ?? '',
      initialImageUrl: widget.story['image_url'] as String?,
      titleCapitalization: TextCapitalization.words,
      titleFormatters: const [StoryTitleCaseFormatter()],
      belowImage: (context) => StoryRouteColorPicker(
        value: _routeColor,
        onChanged: (hex) => setState(() => _routeColor = hex),
      ),
      onError: widget.onError,
      onSubmit: (draft) async {
        final updatedStory = await ApiService().updateStory(
          storyId: widget.storyId,
          title: storyTitleCase(draft.title.trim()),
          summary: draft.summary.trim().isEmpty ? null : draft.summary.trim(),
          text: draft.text.trim().isEmpty ? null : draft.text.trim(),
          imageUrl: draft.imageUrl,
          routeColor: _routeColor,
        );
        RideMapRefresh.notify();
        StoryCatalogRefresh.notify(storyId: widget.storyId, dropMap: true);
        if (mounted) {
          widget.onSaved(updatedStory);
        }
      },
    );
  }
}
