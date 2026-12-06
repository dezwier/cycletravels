import 'package:flutter/material.dart';
import '../../shared/services/api_service.dart';
import '../../shared/widgets/article_editor.dart';

class GuideEditForm extends StatelessWidget {
  final String guideId;
  final Map<String, dynamic> guide;
  final Function(Map<String, dynamic>) onSaved;
  final Function(String) onError;

  const GuideEditForm({
    super.key,
    required this.guideId,
    required this.guide,
    required this.onSaved,
    required this.onError,
  });

  @override
  Widget build(BuildContext context) {
    return ArticleEditor(
      heading: 'Edit Guide',
      actionLabel: 'Save',
      titleHint: 'Enter guide title...',
      contentHint: 'Write your guide in Markdown format...',
      initialTitle: (guide['title'] as String? ?? '').trim(),
      // Without trailing newlines and whitespace.
      initialSummary: (guide['summary'] as String? ?? '').replaceAll(
        RegExp(r'\s+$'),
        '',
      ),
      initialText: guide['text'] as String? ?? '',
      initialImageUrl: guide['image_url'] as String? ?? '',
      imageUrlField: true,
      onError: onError,
      onSubmit: (draft) async {
        final updatedGuide = await ApiService().updateGuide(
          guideId: guideId,
          title: draft.title.trim(),
          summary: draft.summary.trim().isEmpty ? null : draft.summary.trim(),
          text: draft.text.trim().isEmpty ? null : draft.text.trim(),
          imageUrl: draft.imageUrl,
        );
        if (context.mounted) {
          onSaved(updatedGuide);
        }
      },
    );
  }
}
