import 'package:flutter/material.dart';

import 'detail_screen_style.dart';

/// The "Select" / "Select all" / "Clear" text button of a selectable list.
class SelectToggle extends StatelessWidget {
  const SelectToggle({
    super.key,
    required this.hasSelection,
    required this.selecting,
    required this.onStart,
    required this.onSelectAll,
    required this.onClear,
  });

  final bool hasSelection;
  final bool selecting;
  final VoidCallback onStart;
  final VoidCallback onSelectAll;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final label = hasSelection
        ? 'Clear'
        : selecting
        ? 'Select all'
        : 'Select';
    return GestureDetector(
      onTap: hasSelection
          ? onClear
          : selecting
          ? onSelectAll
          : onStart,
      child: Text(
        label,
        style: TextStyle(
          color: DetailScreenPalette.textSecondaryColor(context),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
