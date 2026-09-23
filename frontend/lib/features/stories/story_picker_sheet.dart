import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/services/auth_service.dart';
import 'story_catalog_store.dart';
import 'story_overview_card.dart';

class StoryPickerSheet extends StatefulWidget {
  const StoryPickerSheet({super.key, this.kind = StoryKind.travel});

  final String kind;

  static Future<String?> show(
    BuildContext context, {
    String kind = StoryKind.travel,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StoryPickerSheet(kind: kind),
    );
  }

  @override
  State<StoryPickerSheet> createState() => _StoryPickerSheetState();
}

class _StoryPickerSheetState extends State<StoryPickerSheet> {
  late final StoryCatalogStore _catalog = StoryCatalogStore.forKind(
    widget.kind,
  );

  bool get _planned => widget.kind == StoryKind.planned;
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _catalog.addListener(_onCatalog);
    unawaited(_catalog.hydrate());
  }

  @override
  void dispose() {
    _catalog.removeListener(_onCatalog);
    _scroll.dispose();
    super.dispose();
  }

  void _onCatalog() {
    if (mounted) setState(() {});
  }

  List<Map<String, dynamic>> get _stories {
    final userId = AuthService.userId;
    final matched = [
      for (final story in _catalog.stories)
        if ('${story['kind'] ?? StoryKind.travel}' == widget.kind) story,
    ];
    if (userId == null || userId.isEmpty) return matched;
    return [
      for (final story in matched)
        if (_authorId(story) == userId) story,
    ];
  }

  static String? _authorId(Map<String, dynamic> story) {
    final author = story['author'];
    if (author is Map && author['id'] != null) return '${author['id']}';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _planned ? 'Add to planned travel' : 'Add to travel',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _body(context)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_catalog.listError != null && _stories.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_catalog.listError!, textAlign: TextAlign.center),
        ),
      );
    }
    if (_stories.isEmpty && _catalog.listFetched) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _planned
                ? 'No planned travels yet. Create one from Travels first.'
                : 'No travels yet. Create one from Travels first.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      itemCount: _stories.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        return StoryOverviewCard(
          story: _stories[index],
          cardColor: AppTheme.cardFill(context),
          onSelect: () {
            final id = _stories[index]['id'] as String?;
            if (id != null) Navigator.of(context).pop(id);
          },
        );
      },
    );
  }
}
