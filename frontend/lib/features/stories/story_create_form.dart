import 'package:flutter/material.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shared/widgets/article_editor.dart';
import '../map/ride_line_style.dart';
import 'story_route_color_picker.dart';
import 'story_title.dart';

class StoryCreateForm extends StatefulWidget {
  final Function() onSaved;
  final Function(String) onError;

  const StoryCreateForm({
    super.key,
    required this.onSaved,
    required this.onError,
    this.planned = false,
  });

  final bool planned;

  @override
  State<StoryCreateForm> createState() => _StoryCreateFormState();
}

class _StoryCreateFormState extends State<StoryCreateForm> {
  String _routeColor = RideLineStyle.defaultColorHex;

  @override
  Widget build(BuildContext context) {
    return ArticleEditor(
      heading: widget.planned ? 'Add New Planned Travel' : 'Add New Travel',
      actionLabel: 'Publish',
      titleHint: 'Enter travel title...',
      contentHint: 'Write your travel in Markdown format...',
      titleCapitalization: TextCapitalization.words,
      titleFormatters: const [StoryTitleCaseFormatter()],
      unfocusOnSubmit: true,
      belowImage: (context) => StoryRouteColorPicker(
        value: _routeColor,
        onChanged: (hex) => setState(() => _routeColor = hex),
      ),
      onError: widget.onError,
      onSubmit: (draft) async {
        if (AuthService.userId == null) {
          AppBanner.show(context, 'User ID not found. Please log in again.');
          return;
        }
        final summary = draft.summary.replaceAll(RegExp(r'\s+$'), '');
        await ApiService().createStory(
          title: storyTitleCase(draft.title.trim()),
          summary: summary.isEmpty ? null : summary,
          text: draft.text.trim().isEmpty ? null : draft.text.trim(),
          imageUrl: draft.imageUrl,
          latitude: 0.0,
          longitude: 0.0,
          profileId: AuthService.userId!,
          routeColor: _routeColor,
          kind: widget.planned ? 'planned' : 'travel',
        );
        StoryCatalogRefresh.notify();
        if (mounted) {
          FocusManager.instance.primaryFocus?.unfocus();
          widget.onSaved();
        }
      },
    );
  }
}
