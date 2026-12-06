import 'package:flutter/material.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shared/widgets/article_editor.dart';

class GuideCreateForm extends StatelessWidget {
  final Function() onSaved;
  final Function(String) onError;

  const GuideCreateForm({
    super.key,
    required this.onSaved,
    required this.onError,
  });

  @override
  Widget build(BuildContext context) {
    return ArticleEditor(
      heading: 'Add New Guide',
      actionLabel: 'Publish',
      titleHint: 'Enter guide title...',
      contentHint: 'Write your guide in Markdown format...',
      imageUrlField: true,
      onError: onError,
      onSubmit: (draft) async {
        if (AuthService.userId == null) {
          AppBanner.show(context, 'User ID not found. Please log in again.');
          return;
        }
        final summary = draft.summary.replaceAll(RegExp(r'\s+$'), '');
        await ApiService().createGuide(
          title: draft.title.trim(),
          summary: summary.isEmpty ? null : summary,
          text: draft.text.trim().isEmpty ? null : draft.text.trim(),
          imageUrl: draft.imageUrl,
          profileId: AuthService.userId!,
        );
        if (context.mounted) {
          onSaved();
        }
      },
    );
  }
}
