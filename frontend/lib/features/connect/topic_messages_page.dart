import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';

class TopicMessagesPage extends StatefulWidget {
  final String topicId;
  final String topicTitle;

  const TopicMessagesPage({
    super.key,
    required this.topicId,
    required this.topicTitle,
  });

  @override
  State<TopicMessagesPage> createState() => _TopicMessagesPageState();
}

class _TopicMessagesPageState extends State<TopicMessagesPage> {
  final ApiService _apiService = ApiService();
  final TextEditingController _messageController = TextEditingController();
  final FocusNode _messageFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = true;
  bool _isPosting = false;
  List<Map<String, dynamic>> _messages = [];
  String? _errorMessage;
  double? _pointerStartX;
  double? _pointerCurrentX;
  bool _isHorizontalDrag = false;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    // Listen to focus changes to scroll when keyboard appears
    _messageFocusNode.addListener(_handleFocusChange);
  }

  void _dismissKeyboard() {
    if (_messageFocusNode.hasFocus) {
      FocusScope.of(context).unfocus();
    }
  }

  void _handleFocusChange() {
    if (_messageFocusNode.hasFocus) {
      // Wait for keyboard animation to complete, then scroll to bottom
      // The delay accounts for keyboard animation time (typically 250-300ms)
      Future.delayed(const Duration(milliseconds: 270), () {
        if (mounted && _scrollController.hasClients) {
          // Use addPostFrameCallback to ensure layout is complete
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _scrollController.hasClients) {
              _scrollController.animateTo(
                _scrollController.position.maxScrollExtent,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
              );
            }
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _messageFocusNode.removeListener(_handleFocusChange);
    _messageController.dispose();
    _messageFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final messages = await _apiService.getMessagesByTopic(widget.topicId);
      setState(() {
        _messages = messages;
        _isLoading = false;
      });
      // Scroll to bottom after messages are loaded
      _scrollToBottom();
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  void _scrollToBottom() {
    // Use a small delay to ensure the list is built before scrolling
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _formatTimestamp(String? timestamp) {
    if (timestamp == null) return 'Unknown';
    try {
      final dateTime = DateTime.parse(timestamp);
      final now = DateTime.now();
      final difference = now.difference(dateTime);

      if (difference.inDays == 0) {
        if (difference.inHours == 0) {
          if (difference.inMinutes == 0) {
            return 'Just now';
          }
          return '${difference.inMinutes}m ago';
        }
        return '${difference.inHours}h ago';
      } else if (difference.inDays < 7) {
        return '${difference.inDays}d ago';
      } else {
        return DateFormat('MMM d, y').format(dateTime);
      }
    } catch (e) {
      return timestamp;
    }
  }

  void _replyToMessage(int messageIndex) {
    final message = _messages[messageIndex];
    final messageText = message['message'] as String? ?? '';
    final profile = message['profile'] as Map<String, dynamic>?;
    final userName = profile?['user'] as String? ?? 'Unknown';
    final fullName = profile?['full_name'] as String?;
    final displayName = (fullName != null && fullName.isNotEmpty)
        ? fullName
        : userName;

    // Format message as markdown blockquote
    // Split by lines and add > prefix to each line
    final lines = messageText.split('\n');
    final quotedLines = lines.map((line) => '> $line').join('\n');

    // Add attribution if we have a display name
    final blockquote = '> *$displayName wrote:*\n$quotedLines\n\n';

    // Set the text field content
    _messageController.text = blockquote;

    // Focus the text field and move cursor to end
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) {
        _messageFocusNode.requestFocus();
        _messageController.selection = TextSelection.fromPosition(
          TextPosition(offset: _messageController.text.length),
        );
      }
    });
  }

  Future<void> _editMessage(int messageIndex) async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      return;
    }

    final message = _messages[messageIndex];
    final messageId = message['id'] as String? ?? '';
    final currentMessageText = message['message'] as String? ?? '';

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final editController = TextEditingController(text: currentMessageText);
    final editFocusNode = FocusNode();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        title: Text(
          'Edit Message',
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: SingleChildScrollView(
          child: TextField(
            controller: editController,
            focusNode: editFocusNode,
            maxLines: null,
            minLines: 5,
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'Edit your message...',
              hintStyle: TextStyle(
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2,
                ),
              ),
              filled: true,
              fillColor: isDark ? Colors.grey[800] : Colors.white,
              contentPadding: const EdgeInsets.all(12),
            ),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    final updatedMessageText = editController.text.trim();
    editController.dispose();
    editFocusNode.dispose();

    if (result != true) {
      return;
    }
    if (updatedMessageText.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Message cannot be empty'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    try {
      await _apiService.updateMessage(
        topicId: widget.topicId,
        messageId: messageId,
        message: updatedMessageText,
        profileId: AuthService.userId!,
      );

      if (mounted) {
        _loadMessages();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating message: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteMessage(String messageId) async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      return;
    }

    // Show confirmation dialog
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        title: Text(
          'Delete Message',
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: Text(
          'Are you sure you want to delete this message? This action cannot be undone.',
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await _apiService.deleteMessage(
        topicId: widget.topicId,
        messageId: messageId,
        profileId: AuthService.userId!,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Message deleted successfully')),
        );
        _loadMessages();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting message: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _postMessage() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please log in to post a message')),
        );
      }
      return;
    }

    final messageText = _messageController.text.trim();
    if (messageText.isEmpty) {
      return;
    }

    setState(() {
      _isPosting = true;
    });

    try {
      await _apiService.createMessage(
        topicId: widget.topicId,
        message: messageText,
        profileId: AuthService.userId!,
      );

      if (mounted) {
        _messageController.clear();
        _loadMessages();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error posting message: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPosting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Listener(
      onPointerDown: (event) {
        _pointerStartX = event.position.dx;
        _pointerCurrentX = event.position.dx;
        _isHorizontalDrag = false;
      },
      onPointerMove: (event) {
        if (_pointerStartX != null) {
          final deltaX = event.position.dx - _pointerStartX!;
          // If horizontal movement is significant, mark as horizontal drag
          if (deltaX.abs() > 10) {
            _isHorizontalDrag = true;
          }
          _pointerCurrentX = event.position.dx;
        }
      },
      onPointerUp: (event) {
        if (_pointerStartX != null &&
            _pointerCurrentX != null &&
            _isHorizontalDrag) {
          final deltaX = _pointerCurrentX! - _pointerStartX!;
          final velocity = deltaX.abs() / 50; // Simple velocity approximation
          // Only trigger back navigation if swipe started from left edge (first 50px)
          // This prevents back navigation when swiping on Slidable actions
          final startedFromLeftEdge = _pointerStartX! < 50;
          // Right swipe (positive delta) with sufficient movement and from left edge
          if (deltaX > 50 && velocity > 0.5 && startedFromLeftEdge) {
            Navigator.of(context).pop();
          }
        }
        _pointerStartX = null;
        _pointerCurrentX = null;
        _isHorizontalDrag = false;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.topicTitle, style: const TextStyle(fontSize: 18)),
          backgroundColor: isDark ? Colors.grey[900] : Colors.grey[100],
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: GestureDetector(
          onTap: () {
            // Dismiss keyboard when tapping outside the text field
            _dismissKeyboard();
          },
          behavior: HitTestBehavior.translucent,
          child: _errorMessage != null && _messages.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 64,
                        color: Colors.red,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Error loading messages',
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
                        onPressed: _loadMessages,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: _messages.isEmpty && !_isLoading
                          ? const Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.message,
                                    size: 64,
                                    color: Colors.grey,
                                  ),
                                  SizedBox(height: 16),
                                  Text(
                                    'No messages yet',
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _loadMessages,
                              child: ListView.builder(
                                controller: _scrollController,
                                padding: const EdgeInsets.all(16.0),
                                itemCount: _messages.length,
                                itemBuilder: (context, index) {
                                  final message = _messages[index];
                                  final messageId =
                                      message['id'] as String? ?? '';
                                  final messageText =
                                      message['message'] as String? ?? '';
                                  final timestamp =
                                      message['timestamp'] as String?;
                                  final profile =
                                      message['profile']
                                          as Map<String, dynamic>?;
                                  final profileId = profile?['id'] as String?;
                                  final userName =
                                      profile?['user'] as String? ?? 'Unknown';
                                  final fullName =
                                      profile?['full_name'] as String?;
                                  final imageUrl =
                                      profile?['image_url'] as String?;
                                  final displayName =
                                      (fullName != null && fullName.isNotEmpty)
                                      ? fullName
                                      : userName;
                                  final isOwnMessage =
                                      AuthService.isLoggedIn &&
                                      AuthService.userId != null &&
                                      profileId == AuthService.userId;

                                  final messageCard = Card(
                                    margin: EdgeInsets.zero,
                                    elevation: 1,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    color: isDark
                                        ? Colors.grey[900]
                                        : Colors.grey[100],
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16.0,
                                        16.0,
                                        16.0,
                                        12.0,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              if (imageUrl != null &&
                                                  imageUrl.isNotEmpty)
                                                CircleAvatar(
                                                  radius: 16,
                                                  backgroundImage: NetworkImage(
                                                    imageUrl,
                                                  ),
                                                  onBackgroundImageError:
                                                      (_, __) {},
                                                )
                                              else
                                                CircleAvatar(
                                                  radius: 16,
                                                  backgroundColor: isDark
                                                      ? Colors.grey[700]
                                                      : Colors.grey[300],
                                                  child: Icon(
                                                    Icons.person,
                                                    size: 16,
                                                    color: isDark
                                                        ? Colors.white70
                                                        : Colors.black54,
                                                  ),
                                                ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      displayName,
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: isDark
                                                            ? Colors.white
                                                            : Colors.black87,
                                                      ),
                                                    ),
                                                    Text(
                                                      _formatTimestamp(
                                                        timestamp,
                                                      ),
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .onSurface
                                                            .withValues(
                                                              alpha: 0.6,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Text(
                                                '#${index + 1}',
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w300,
                                                  color: Theme.of(
                                                    context,
                                                  ).colorScheme.primary,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          MarkdownBody(
                                            data: messageText,
                                            styleSheet: MarkdownStyleSheet(
                                              p: TextStyle(
                                                fontSize: 15,
                                                height: 1.6,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                              h1: TextStyle(
                                                fontSize: 24,
                                                fontWeight: FontWeight.bold,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                              h2: TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.bold,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                              h3: TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.bold,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                              strong: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                              em: TextStyle(
                                                fontStyle: FontStyle.italic,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                              code: TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 14,
                                                backgroundColor: isDark
                                                    ? Colors.grey[800]
                                                    : Colors.grey[200],
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                              codeblockDecoration:
                                                  BoxDecoration(
                                                    color: isDark
                                                        ? Colors.grey[800]
                                                        : Colors.grey[200],
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          4,
                                                        ),
                                                  ),
                                              blockquote: TextStyle(
                                                fontSize: 15,
                                                height: 1.6,
                                                color: isDark
                                                    ? Colors.grey[400]
                                                    : Colors.grey[600],
                                              ),
                                              blockquoteDecoration:
                                                  BoxDecoration(
                                                    border: Border(
                                                      left: BorderSide(
                                                        color: Colors
                                                            .green
                                                            .shade800,
                                                        width: 3,
                                                      ),
                                                    ),
                                                  ),
                                              blockquotePadding:
                                                  const EdgeInsets.fromLTRB(
                                                    16,
                                                    0,
                                                    0,
                                                    0,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );

                                  // Only show swipe actions if user is logged in
                                  if (!AuthService.isLoggedIn) {
                                    return Container(
                                      margin: const EdgeInsets.only(
                                        bottom: 12.0,
                                      ),
                                      child: messageCard,
                                    );
                                  }

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 12.0),
                                    child: Slidable(
                                      key: ValueKey(messageId),
                                      endActionPane: ActionPane(
                                        motion: const StretchMotion(),
                                        children: [
                                          SlidableAction(
                                            onPressed: (_) =>
                                                _replyToMessage(index),
                                            backgroundColor: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                            foregroundColor: Colors.white,
                                            icon: Icons.reply,
                                            label: 'Reply',
                                            borderRadius:
                                                const BorderRadius.all(
                                                  Radius.circular(8),
                                                ),
                                          ),
                                          if (isOwnMessage)
                                            SlidableAction(
                                              onPressed: (_) =>
                                                  _editMessage(index),
                                              backgroundColor: Colors.orange,
                                              foregroundColor: Colors.white,
                                              icon: Icons.edit,
                                              label: 'Edit',
                                              borderRadius:
                                                  const BorderRadius.all(
                                                    Radius.circular(8),
                                                  ),
                                            ),
                                          if (isOwnMessage)
                                            SlidableAction(
                                              onPressed: (_) =>
                                                  _deleteMessage(messageId),
                                              backgroundColor:
                                                  const Color.fromARGB(
                                                    255,
                                                    231,
                                                    30,
                                                    16,
                                                  ),
                                              foregroundColor: Colors.white,
                                              icon: Icons.delete,
                                              label: 'Delete',
                                              borderRadius:
                                                  const BorderRadius.all(
                                                    Radius.circular(8),
                                                  ),
                                            ),
                                        ],
                                      ),
                                      child: messageCard,
                                    ),
                                  );
                                },
                              ),
                            ),
                    ),
                    if (AuthService.isLoggedIn)
                      Container(
                        decoration: BoxDecoration(
                          color: isDark ? Colors.grey[900] : Colors.grey[100],
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 4,
                              offset: const Offset(0, -2),
                            ),
                          ],
                        ),
                        child: SafeArea(
                          top: false,
                          child: Card(
                            margin: EdgeInsets.zero,
                            elevation: 0,
                            color: isDark ? Colors.grey[900] : Colors.grey[100],
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.only(
                                topLeft: Radius.circular(0),
                                topRight: Radius.circular(0),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12.0),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _messageController,
                                      focusNode: _messageFocusNode,
                                      maxLines: null,
                                      minLines: 1,
                                      textInputAction: TextInputAction.newline,
                                      decoration: InputDecoration(
                                        hintText: 'Write a message...',
                                        hintStyle: TextStyle(
                                          color: isDark
                                              ? Colors.grey[500]
                                              : Colors.grey[600],
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          borderSide: BorderSide(
                                            color: isDark
                                                ? Colors.grey[700]!
                                                : Colors.grey[300]!,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          borderSide: BorderSide(
                                            color: isDark
                                                ? Colors.grey[700]!
                                                : Colors.grey[300]!,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          borderSide: BorderSide(
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                            width: 2,
                                          ),
                                        ),
                                        filled: true,
                                        fillColor: isDark
                                            ? Colors.grey[800]
                                            : Colors.white,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 12,
                                            ),
                                      ),
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                      onSubmitted: (_) => _postMessage(),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    decoration: BoxDecoration(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: IconButton(
                                      icon: const Icon(
                                        Icons.send,
                                        color: Colors.white,
                                      ),
                                      onPressed: _isPosting
                                          ? null
                                          : _postMessage,
                                    ),
                                  ),
                                ],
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
  }
}
