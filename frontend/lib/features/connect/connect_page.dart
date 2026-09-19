import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shell/shell_overlay_panel.dart';
import '../profiles/widgets/profile_section_wrapper.dart';
import 'topic_create_form.dart';
import 'topic_messages_page.dart';

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  final ApiService _apiService = ApiService();
  bool _isLoadingForums = true;
  List<Map<String, dynamic>> _forums = [];
  String? _errorMessage;
  Map<String, bool> _expandedForums = {}; // Track which forums are expanded
  Map<String, List<Map<String, dynamic>>> _forumTopics =
      {}; // Cache topics for each forum
  Map<String, bool> _loadingTopics =
      {}; // Track which forums are loading topics
  bool _isLoadingRecentTopics = true;
  List<Map<String, dynamic>> _recentTopics = [];
  Map<String, Color> _forumColorMap = {}; // Map forum titles to unique colors

  @override
  void initState() {
    super.initState();
    _loadForums();
    _loadRecentTopics();
  }

  Future<void> _loadForums() async {
    setState(() {
      _isLoadingForums = true;
      _errorMessage = null;
    });

    try {
      final forums = await _apiService.getAllForums();
      setState(() {
        _forums = forums;
        _isLoadingForums = false;
        // Initialize color mapping for forums
        _initializeForumColors(forums);
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoadingForums = false;
      });
    }
  }

  Future<void> _loadTopicsForForum(String forumId) async {
    setState(() {
      _loadingTopics[forumId] = true;
    });

    try {
      final topics = await _apiService.getTopicsByForum(forumId);
      setState(() {
        _forumTopics[forumId] = topics;
        _loadingTopics[forumId] = false;
      });
    } catch (e) {
      setState(() {
        _loadingTopics[forumId] = false;
        // Silently fail - topics will just show empty
      });
    }
  }

  Future<void> _loadRecentTopics() async {
    setState(() {
      _isLoadingRecentTopics = true;
    });

    try {
      final topics = await _apiService.getRecentTopics(limit: 10);
      setState(() {
        _recentTopics = topics;
        _isLoadingRecentTopics = false;
        // Ensure colors are initialized from recent topics as well
        _ensureForumColorsInitialized(topics);
      });
    } catch (e) {
      setState(() {
        _isLoadingRecentTopics = false;
        // Silently fail - recent topics will just show empty
      });
    }
  }

  void _initializeForumColors(List<Map<String, dynamic>> forums) {
    // Collect all unique forum titles
    final Set<String> uniqueForumTitles = {};
    for (final forum in forums) {
      final title = forum['title'] as String? ?? '';
      if (title.isNotEmpty) {
        uniqueForumTitles.add(title);
      }
    }

    _assignColorsToForums(uniqueForumTitles);
  }

  void _ensureForumColorsInitialized(List<Map<String, dynamic>> topics) {
    // Collect unique forum titles from topics
    final Set<String> uniqueForumTitles = {};
    for (final topic in topics) {
      final forumTitle = topic['forum_title'] as String? ?? '';
      if (forumTitle.isNotEmpty) {
        uniqueForumTitles.add(forumTitle);
      }
    }

    // Merge with existing forums and reassign all colors consistently
    final allForumTitles = <String>{
      ..._forumColorMap.keys,
      ...uniqueForumTitles,
    };
    if (allForumTitles.isNotEmpty) {
      _assignColorsToForums(allForumTitles);
    }
  }

  void _assignColorsToForums(Set<String> forumTitles) {
    // Sort forums by title to ensure consistent color assignment
    final sortedTitles = forumTitles.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final colors = [
      AppTheme.darkGreen,
      Colors.blue,
      const Color.fromARGB(255, 238, 143, 0),
      const Color.fromARGB(255, 147, 24, 24),
      const Color.fromARGB(255, 91, 91, 91),
    ];

    // Clear and reassign all colors based on sorted order
    // This ensures each forum always gets the same color
    _forumColorMap.clear();
    for (int i = 0; i < sortedTitles.length && i < colors.length; i++) {
      _forumColorMap[sortedTitles[i]] = colors[i];
    }
  }

  Color _getForumLabelColor(String forumTitle) {
    // Return assigned color or default to first color if not found
    return _forumColorMap[forumTitle] ?? AppTheme.darkGreen;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: _isLoadingForums
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 64, color: Colors.red),
                  const SizedBox(height: 16),
                  Text(
                    'Error loading forums',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32.0),
                    child: Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _loadForums,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: () async {
                await _loadForums();
                await _loadRecentTopics();
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  12,
                  12,
                  12,
                  ShellOverlayPanel.contentBottomInset(context),
                ),
                child: Column(
                  children: [
                    ProfileSectionWrapper(
                      title: 'Recent Topics',
                      child: Card(
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        color: isDark ? Colors.grey[900] : Colors.grey[100],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16.0,
                            vertical: 8.0,
                          ),
                          child: _isLoadingRecentTopics
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16.0),
                                  child: Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                )
                              : _recentTopics.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16.0,
                                  ),
                                  child: Text(
                                    'No recent topics',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.7),
                                    ),
                                  ),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: _recentTopics.asMap().entries.map((
                                    entry,
                                  ) {
                                    final index = entry.key;
                                    final topic = entry.value;
                                    final topicId =
                                        topic['id'] as String? ?? '';
                                    final topicTitle =
                                        topic['title'] as String? ?? 'Untitled';
                                    final forumTitle =
                                        topic['forum_title'] as String? ??
                                        'Unknown Forum';
                                    final messageCount =
                                        topic['message_count'] as int? ?? 0;
                                    final forumColor = _getForumLabelColor(
                                      forumTitle,
                                    );

                                    return Column(
                                      children: [
                                        if (index > 0)
                                          Divider(
                                            height: 1,
                                            thickness: 1,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withValues(alpha: 0.12),
                                          ),
                                        InkWell(
                                          onTap: () {
                                            Navigator.of(context).push(
                                              PageRouteBuilder(
                                                pageBuilder:
                                                    (
                                                      context,
                                                      animation,
                                                      secondaryAnimation,
                                                    ) => TopicMessagesPage(
                                                      topicId: topicId,
                                                      topicTitle: topicTitle,
                                                    ),
                                                transitionsBuilder:
                                                    (
                                                      context,
                                                      animation,
                                                      secondaryAnimation,
                                                      child,
                                                    ) {
                                                      const begin = Offset(
                                                        1.0,
                                                        0.0,
                                                      );
                                                      const end = Offset.zero;
                                                      const curve = Curves.ease;

                                                      var tween =
                                                          Tween(
                                                            begin: begin,
                                                            end: end,
                                                          ).chain(
                                                            CurveTween(
                                                              curve: curve,
                                                            ),
                                                          );

                                                      return SlideTransition(
                                                        position: animation
                                                            .drive(tween),
                                                        child: child,
                                                      );
                                                    },
                                              ),
                                            );
                                          },
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 8.0,
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Row(
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          topicTitle,
                                                          style: TextStyle(
                                                            fontSize: 15,
                                                            fontWeight:
                                                                FontWeight.w500,
                                                            color: isDark
                                                                ? Colors.white
                                                                : Colors
                                                                      .black87,
                                                          ),
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 8,
                                                              vertical: 4,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: forumColor
                                                              .withValues(
                                                                alpha: 0.2,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                12,
                                                              ),
                                                        ),
                                                        child: Text(
                                                          forumTitle,
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: forumColor,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  constraints:
                                                      const BoxConstraints(
                                                        minWidth: 20,
                                                        minHeight: 20,
                                                      ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .onSurface
                                                        .withValues(alpha: 0.1),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: Center(
                                                    child: Text(
                                                      '$messageCount',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .onSurface
                                                            .withValues(
                                                              alpha: 0.7,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ProfileSectionWrapper(
                      title: 'All Forums',
                      child: Card(
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        color: isDark ? Colors.grey[900] : Colors.grey[100],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16.0,
                            vertical: 8.0,
                          ),
                          child: _forums.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16.0,
                                  ),
                                  child: Text(
                                    'No forums available',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.7),
                                    ),
                                  ),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: _forums.asMap().entries.map((
                                    entry,
                                  ) {
                                    final index = entry.key;
                                    final forum = entry.value;
                                    final forumId =
                                        forum['id'] as String? ?? '';
                                    final title =
                                        forum['title'] as String? ?? 'Untitled';
                                    final description =
                                        forum['description'] as String?;
                                    final isExpanded =
                                        _expandedForums[forumId] ?? false;
                                    final topics = _forumTopics[forumId] ?? [];
                                    final isLoadingTopics =
                                        _loadingTopics[forumId] ?? false;

                                    return Column(
                                      children: [
                                        if (index > 0)
                                          Divider(
                                            height: 1,
                                            thickness: 1,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withValues(alpha: 0.12),
                                          ),
                                        InkWell(
                                          onTap: () {
                                            setState(() {
                                              _expandedForums[forumId] =
                                                  !isExpanded;
                                              // Load topics if not already loaded
                                              if (!isExpanded &&
                                                  !_forumTopics.containsKey(
                                                    forumId,
                                                  )) {
                                                _loadTopicsForForum(forumId);
                                              }
                                            });
                                          },
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 8.0,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(
                                                            title,
                                                            style: TextStyle(
                                                              fontSize: 16,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color: isDark
                                                                  ? Colors.white
                                                                  : Colors
                                                                        .black87,
                                                            ),
                                                          ),
                                                          if (description !=
                                                                  null &&
                                                              description
                                                                  .isNotEmpty) ...[
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            Text(
                                                              description,
                                                              style: TextStyle(
                                                                fontSize: 13,
                                                                color:
                                                                    Theme.of(
                                                                          context,
                                                                        )
                                                                        .colorScheme
                                                                        .onSurface
                                                                        .withValues(
                                                                          alpha:
                                                                              0.7,
                                                                        ),
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                    ),
                                                    Icon(
                                                      isExpanded
                                                          ? Icons.expand_less
                                                          : Icons.expand_more,
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurface
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                                    ),
                                                  ],
                                                ),
                                                // Topics list (accordion content)
                                                if (isExpanded) ...[
                                                  const SizedBox(height: 6),
                                                  if (isLoadingTopics)
                                                    const Padding(
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                            vertical: 16.0,
                                                          ),
                                                      child: Center(
                                                        child: SizedBox(
                                                          width: 20,
                                                          height: 20,
                                                          child:
                                                              CircularProgressIndicator(
                                                                strokeWidth: 2,
                                                              ),
                                                        ),
                                                      ),
                                                    )
                                                  else if (topics.isEmpty)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                            left: 20.0,
                                                            top: 8.0,
                                                            bottom: 8.0,
                                                          ),
                                                      child: Text(
                                                        'No topics yet',
                                                        style: TextStyle(
                                                          fontSize: 13,
                                                          color:
                                                              Theme.of(context)
                                                                  .colorScheme
                                                                  .onSurface
                                                                  .withValues(
                                                                    alpha: 0.5,
                                                                  ),
                                                          fontStyle:
                                                              FontStyle.italic,
                                                        ),
                                                      ),
                                                    )
                                                  else
                                                    ...topics.map((topic) {
                                                      final topicTitle =
                                                          topic['title']
                                                              as String? ??
                                                          'Untitled';
                                                      final messageCount =
                                                          topic['message_count']
                                                              as int? ??
                                                          0;

                                                      final topicId =
                                                          topic['id']
                                                              as String? ??
                                                          '';

                                                      return Padding(
                                                        padding:
                                                            const EdgeInsets.only(
                                                              left: 20.0,
                                                              top: 2.0,
                                                              bottom: 2.0,
                                                            ),
                                                        child: InkWell(
                                                          onTap: () {
                                                            Navigator.of(
                                                              context,
                                                            ).push(
                                                              PageRouteBuilder(
                                                                pageBuilder:
                                                                    (
                                                                      context,
                                                                      animation,
                                                                      secondaryAnimation,
                                                                    ) => TopicMessagesPage(
                                                                      topicId:
                                                                          topicId,
                                                                      topicTitle:
                                                                          topicTitle,
                                                                    ),
                                                                transitionsBuilder:
                                                                    (
                                                                      context,
                                                                      animation,
                                                                      secondaryAnimation,
                                                                      child,
                                                                    ) {
                                                                      const begin =
                                                                          Offset(
                                                                            1.0,
                                                                            0.0,
                                                                          );
                                                                      const end =
                                                                          Offset
                                                                              .zero;
                                                                      const curve =
                                                                          Curves
                                                                              .ease;

                                                                      var tween =
                                                                          Tween(
                                                                            begin:
                                                                                begin,
                                                                            end:
                                                                                end,
                                                                          ).chain(
                                                                            CurveTween(
                                                                              curve: curve,
                                                                            ),
                                                                          );

                                                                      return SlideTransition(
                                                                        position:
                                                                            animation.drive(
                                                                              tween,
                                                                            ),
                                                                        child:
                                                                            child,
                                                                      );
                                                                    },
                                                              ),
                                                            );
                                                          },
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                4,
                                                              ),
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  vertical: 4.0,
                                                                ),
                                                            child: Row(
                                                              children: [
                                                                Expanded(
                                                                  child: Text(
                                                                    topicTitle,
                                                                    style: TextStyle(
                                                                      fontSize:
                                                                          13,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w500,
                                                                      color:
                                                                          isDark
                                                                          ? Colors.white70
                                                                          : Colors.black87,
                                                                    ),
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 8,
                                                                ),
                                                                Container(
                                                                  constraints:
                                                                      const BoxConstraints(
                                                                        minWidth:
                                                                            18,
                                                                        minHeight:
                                                                            18,
                                                                      ),
                                                                  padding:
                                                                      const EdgeInsets.symmetric(
                                                                        horizontal:
                                                                            5,
                                                                        vertical:
                                                                            2,
                                                                      ),
                                                                  decoration: BoxDecoration(
                                                                    color:
                                                                        Theme.of(
                                                                          context,
                                                                        ).colorScheme.onSurface.withValues(
                                                                          alpha:
                                                                              0.1,
                                                                        ),
                                                                    shape: BoxShape
                                                                        .circle,
                                                                  ),
                                                                  child: Center(
                                                                    child: Text(
                                                                      '$messageCount',
                                                                      style: TextStyle(
                                                                        fontSize:
                                                                            11,
                                                                        fontWeight:
                                                                            FontWeight.w500,
                                                                        color:
                                                                            Theme.of(
                                                                              context,
                                                                            ).colorScheme.onSurface.withValues(
                                                                              alpha: 0.7,
                                                                            ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      );
                                                    }).toList(),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: ShellOverlayPanel.bottomChromeHeight(context),
        ),
        child: FloatingActionButton.small(
          onPressed: () {
            if (!AuthService.isLoggedIn) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please log in to create a topic'),
                ),
              );
              return;
            }
            _showCreateTopicDialog(context);
          },
          backgroundColor: AppTheme.darkGreen,
          child: const Icon(Icons.add, color: Colors.white),
        ),
      ),
    );
  }

  void _showCreateTopicDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => TopicCreateForm(
        forums: _forums,
        onSaved: () {
          Navigator.of(context).pop();
          // Clear topic cache so new topics appear
          setState(() {
            _forumTopics.clear();
            _expandedForums.clear();
          });
          _loadForums(); // Refresh the list
          _loadRecentTopics(); // Refresh recent topics
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Topic created successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        },
        onError: (error) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error creating topic: $error'),
              backgroundColor: Colors.red,
            ),
          );
        },
      ),
    );
  }
}
