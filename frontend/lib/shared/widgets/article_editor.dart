import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/themes/app_theme.dart';
import '../cache/app_cache.dart';
import '../services/api_service.dart';
import 'app_banner.dart';

/// What the editor hands to its form on Publish or Save. [imageUrl] is the new image: an
/// upload, or (with an image URL field) the URL typed; null when neither.
class ArticleDraft {
  const ArticleDraft({
    required this.title,
    required this.summary,
    required this.text,
    required this.imageUrl,
  });

  final String title;
  final String summary;
  final String text;
  final String? imageUrl;
}

/// The bottom sheet the guide and travel forms share: title, image, summary and Markdown
/// content. The form passes its text and what to do with the draft ([onSubmit]).
class ArticleEditor extends StatefulWidget {
  const ArticleEditor({
    super.key,
    required this.heading,
    required this.actionLabel,
    required this.titleHint,
    required this.contentHint,
    required this.onSubmit,
    required this.onError,
    this.initialTitle = '',
    this.initialSummary = '',
    this.initialText = '',
    this.initialImageUrl,
    this.imageUrlField = false,
    this.titleCapitalization = TextCapitalization.none,
    this.titleFormatters = const [],
    this.belowImage,
    this.unfocusOnSubmit = false,
  });

  final String heading;
  final String actionLabel;
  final String titleHint;
  final String contentHint;
  final String initialTitle;
  final String initialSummary;
  final String initialText;

  /// The current image. With [imageUrlField] it fills the URL field; without it, it is
  /// shown as the preview until another image is picked or it is cleared.
  final String? initialImageUrl;

  /// Show an "Or enter image URL" field (guides).
  final bool imageUrlField;
  final TextCapitalization titleCapitalization;
  final List<TextInputFormatter> titleFormatters;

  /// Extra fields between the image and the summary (the travel route colour).
  final WidgetBuilder? belowImage;
  final bool unfocusOnSubmit;

  /// Save the draft; throw to report an error through [onError].
  final Future<void> Function(ArticleDraft draft) onSubmit;
  final void Function(String message) onError;

  @override
  State<ArticleEditor> createState() => _ArticleEditorState();
}

class _ArticleEditorState extends State<ArticleEditor> {
  final ApiService _apiService = ApiService();
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _summaryController;
  late final TextEditingController _textController;
  late final TextEditingController _imageUrlController;
  String? _previewUrl;
  File? _selectedImage;
  bool _isSaving = false;
  bool _isUploadingImage = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle);
    _summaryController = TextEditingController(text: widget.initialSummary);
    _textController = TextEditingController(text: widget.initialText);
    final initialImage = widget.initialImageUrl?.trim() ?? '';
    _imageUrlController = TextEditingController(
      text: widget.imageUrlField ? initialImage : '',
    );
    _previewUrl = !widget.imageUrlField && initialImage.isNotEmpty
        ? initialImage
        : null;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _summaryController.dispose();
    _textController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.unfocusOnSubmit) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _isSaving = true);
    try {
      String? imageUrl;
      if (_selectedImage != null) {
        setState(() => _isUploadingImage = true);
        try {
          imageUrl = await _apiService.uploadImage(_selectedImage!);
        } catch (e) {
          if (mounted) {
            AppBanner.show(context, 'Failed to upload image: $e');
          }
          setState(() => _isUploadingImage = false);
          return;
        }
        setState(() => _isUploadingImage = false);
      } else if (widget.imageUrlField &&
          _imageUrlController.text.trim().isNotEmpty) {
        imageUrl = _imageUrlController.text.trim();
      }
      await widget.onSubmit(
        ArticleDraft(
          title: _titleController.text,
          summary: _summaryController.text,
          text: _textController.text,
          imageUrl: imageUrl,
        ),
      );
    } catch (e) {
      if (mounted) {
        widget.onError(e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _pickImage() async {
    final ImagePicker picker = ImagePicker();
    final source = await showDialog<ImageSource>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select Image Source'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Camera'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final XFile? image = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (image != null) {
        setState(() {
          _selectedImage = File(image.path);
          _imageUrlController.clear(); // a picked image replaces a typed URL
        });
      }
    } catch (e) {
      if (mounted) {
        AppBanner.show(context, 'Failed to pick image: $e');
      }
    }
  }

  void _clearImage() {
    setState(() {
      _selectedImage = null;
      _imageUrlController.clear();
      _previewUrl = null;
    });
  }

  void _showMarkdownHelp() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Markdown Help'),
        content: const SingleChildScrollView(
          child: Text(
            'Markdown Syntax:\n\n'
            '# Heading 1\n'
            '## Heading 2\n'
            '### Heading 3\n'
            '**bold** or __bold__\n'
            '*italic* or _italic_\n'
            '- List item\n'
            '1. Numbered list\n'
            '[Link](url)\n'
            '![Image](url)\n'
            '`inline code`\n'
            '```\ncode block\n```\n'
            '> Blockquote',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  static const _noBorder = InputDecoration(
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    errorBorder: InputBorder.none,
    disabledBorder: InputBorder.none,
  );

  Color _onSurface(BuildContext context, double alpha) =>
      Theme.of(context).colorScheme.onSurface.withValues(alpha: alpha);

  Color _strongText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? Colors.white
      : Colors.black87;

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.heading,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: _strongText(context),
              ),
            ),
          ),
          TextButton(
            onPressed: (_isSaving || _isUploadingImage) ? null : _submit,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.darkGreen,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: Text(
              widget.actionLabel,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _titleField(BuildContext context) {
    return TextFormField(
      controller: _titleController,
      textCapitalization: widget.titleCapitalization,
      inputFormatters: widget.titleFormatters,
      style: TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.bold,
        height: 1.2,
        color: _strongText(context),
      ),
      decoration: _noBorder.copyWith(
        hintText: widget.titleHint,
        hintStyle: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.bold,
          color: _onSurface(context, 0.3),
        ),
        contentPadding: EdgeInsets.zero,
        isDense: true,
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Title is required';
        }
        return null;
      },
      maxLines: 1,
      textInputAction: TextInputAction.next,
    );
  }

  Widget _cachedPreview(String url) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: AppCachedImage(
        imageUrl: url,
        fit: BoxFit.cover,
        errorWidget: (context, url, error) {
          return Icon(Icons.broken_image, color: Colors.grey[600]);
        },
      ),
    );
  }

  Widget _imagePreview() {
    if (_selectedImage != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(_selectedImage!, fit: BoxFit.cover),
      );
    }
    final typed = _imageUrlController.text.trim();
    if (typed.isNotEmpty) return _cachedPreview(typed);
    if (_previewUrl != null) return _cachedPreview(_previewUrl!);
    return Icon(Icons.image, size: 40, color: Colors.grey[600]);
  }

  Widget _imageSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Image',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[400]!),
              ),
              child: _imagePreview(),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ElevatedButton.icon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Pick Image'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.darkGreen,
                      foregroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _clearImage,
                    icon: const Icon(Icons.clear),
                    label: const Text('Clear'),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (widget.imageUrlField) ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: _imageUrlController,
            decoration: InputDecoration(
              labelText: 'Or enter image URL (optional)',
              hintText: 'https://example.com/image.jpg',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.next,
            onChanged: (value) {
              setState(() {
                if (value.isNotEmpty) {
                  _selectedImage = null; // a typed URL replaces a picked image
                }
              });
            },
          ),
        ],
      ],
    );
  }

  Widget _summaryField(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.darkGreen.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: AppTheme.darkGreen.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: TextFormField(
        controller: _summaryController,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          height: 1.5,
          color: _onSurface(context, 0.9),
        ),
        decoration: _noBorder.copyWith(
          hintText: 'Add a brief summary (optional)...',
          hintStyle: TextStyle(color: _onSurface(context, 0.5)),
          contentPadding: EdgeInsets.zero,
          isDense: true,
        ),
        maxLines: 3,
        minLines: 1,
        textInputAction: TextInputAction.newline,
        keyboardType: TextInputType.multiline,
      ),
    );
  }

  Widget _contentSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Content',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: _onSurface(context, 0.8),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '(Markdown)',
              style: TextStyle(fontSize: 14, color: _onSurface(context, 0.6)),
            ),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.help_outline, size: 16),
              label: const Text('Help'),
              onPressed: _showMarkdownHelp,
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.grey[900]
                : Colors.grey[50],
            borderRadius: BorderRadius.circular(8),
          ),
          child: TextFormField(
            controller: _textController,
            style: TextStyle(
              fontSize: 16,
              height: 1.7,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            decoration: _noBorder.copyWith(
              hintText: widget.contentHint,
              hintStyle: TextStyle(color: _onSurface(context, 0.5)),
            ),
            maxLines: null,
            minLines: 15,
            textInputAction: TextInputAction.newline,
            keyboardType: TextInputType.multiline,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final belowImage = widget.belowImage;
    return Container(
      height: MediaQuery.of(context).size.height * 0.93,
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          _header(context),
          const Divider(height: 1),
          Expanded(
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _titleField(context),
                    const SizedBox(height: 22),
                    _imageSection(context),
                    if (belowImage != null) ...[
                      const SizedBox(height: 22),
                      belowImage(context),
                    ],
                    const SizedBox(height: 22),
                    _summaryField(context),
                    const SizedBox(height: 8),
                    _contentSection(context),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
