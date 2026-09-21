import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/services/auth_service.dart';
import 'story_catalog_store.dart';
import 'story_overview_card.dart';

class StoryPickerSheet extends StatefulWidget {
  const StoryPickerSheet({super.key});

  static Future<String?> show(BuildContext context) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const StoryPickerSheet(),
    );
  }

  @override
  State<StoryPickerSheet> createState() => _StoryPickerSheetState();
}

class _StoryPickerSheetState extends State<StoryPickerSheet> {
  final StoryCatalogStore _catalog = StoryCatalogStore.instance;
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
    if (userId == null || userId.isEmpty) return _catalog.stories;
    return [
      for (final story in _catalog.stories)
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
                const Expanded(
                  child: Text(
                    'Add to travel',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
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
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No travels yet. Create one from the Travels tab first.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      itemCount: _stories.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        return StoryOverviewCard(
          story: _stories[index],
          cardColor: isDark ? Colors.grey[900]! : Colors.grey[100]!,
          onSelect: () {
            final id = _stories[index]['id'] as String?;
            if (id != null) Navigator.of(context).pop(id);
          },
        );
      },
    );
  }
}
