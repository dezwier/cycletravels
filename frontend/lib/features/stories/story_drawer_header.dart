import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Handle-adjacent header: story title, date/author subtitle, and action badge.
class StoryDrawerHeader extends StatelessWidget {
  final String title;
  final String? timeUpdated;
  final String? authorName;
  final bool showOwnerActions;
  final bool isDeleting;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onDismiss;

  const StoryDrawerHeader({
    super.key,
    required this.title,
    this.timeUpdated,
    this.authorName,
    required this.showOwnerActions,
    required this.isDeleting,
    required this.onEdit,
    required this.onDelete,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.bold,
        );
    final subtitleText = _subtitle();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 12.0, 12.0, 0.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: titleStyle,
                  softWrap: true,
                ),
              ),
              const SizedBox(width: 8),
              _buildActionBadge(context),
            ],
          ),
          if (subtitleText.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitleText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.7),
                  ),
            ),
          ],
        ],
      ),
    );
  }

  String _subtitle() {
    final parts = <String>[
      if (_formattedDate.isNotEmpty) _formattedDate,
      if (authorName != null && authorName!.trim().isNotEmpty)
        authorName!.trim(),
    ];
    return parts.join(' • ');
  }

  String get _formattedDate {
    if (timeUpdated == null) return '';
    try {
      return DateFormat('MMM d, y').format(DateTime.parse(timeUpdated!));
    } catch (_) {
      return timeUpdated!;
    }
  }

  Widget _buildActionBadge(BuildContext context) {
    final items = <Widget>[];
    if (showOwnerActions && !isDeleting) {
      items.add(
        _HeaderIconButton(
          icon: Icons.edit_outlined,
          tooltip: 'Edit story',
          onPressed: onEdit,
        ),
      );
      items.add(
        _HeaderIconButton(
          icon: Icons.delete_outline,
          tooltip: 'Delete story',
          color: Colors.red,
          onPressed: onDelete,
        ),
      );
    }
    if (isDeleting) {
      items.add(
        const SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      );
    }
    items.add(
      _HeaderIconButton(
        icon: Icons.close,
        tooltip: 'Close',
        onPressed: onDismiss,
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        runSpacing: 4,
        children: items,
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color? color;
  final VoidCallback onPressed;

  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        icon: Icon(icon, size: 19, color: color),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(
          minWidth: 32,
          minHeight: 32,
        ),
        visualDensity: const VisualDensity(horizontal: 0, vertical: 0),
        onPressed: onPressed,
        tooltip: tooltip,
      ),
    );
  }
}
