import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../../core/themes/app_theme.dart';

const storyRouteColorPalette = [
  '#E53935',
  '#FB8C00',
  '#F9A825',
  '#43A047',
  '#1E88E5',
  '#8E24AA',
  '#EC407A',
  '#212121',
];

class StoryRouteColorPicker extends StatelessWidget {
  const StoryRouteColorPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  bool get _isCustom => !storyRouteColorPalette.contains(value);

  Future<void> _pickCustom(BuildContext context) async {
    var picked = colorFromHex(value);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Route color'),
          content: SingleChildScrollView(
            child: ColorPicker(
              pickerColor: picked,
              onColorChanged: (color) => picked = color,
              enableAlpha: false,
              hexInputBar: true,
              labelTypes: const [],
              pickerAreaHeightPercent: 0.7,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: AppTheme.darkGreen),
              child: const Text('Choose'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      onChanged(hexFromColor(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Route color',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            const count = 9;
            const spacing = 8.0;
            final swatch = ((constraints.maxWidth - spacing * (count - 1)) /
                    count)
                .clamp(22.0, 32.0);
            return Row(
              children: [
                for (var i = 0; i < storyRouteColorPalette.length; i++) ...[
                  if (i > 0) SizedBox(width: spacing),
                  _ColorSwatch(
                    size: swatch,
                    hex: storyRouteColorPalette[i],
                    selected: value == storyRouteColorPalette[i],
                    onTap: () => onChanged(storyRouteColorPalette[i]),
                  ),
                ],
                SizedBox(width: spacing),
                _ColorSwatch(
                  size: swatch,
                  hex: _isCustom ? value : null,
                  selected: _isCustom,
                  onTap: () => _pickCustom(context),
                  custom: true,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    this.hex,
    required this.selected,
    required this.onTap,
    this.custom = false,
    this.size = 32,
  });

  final String? hex;
  final bool selected;
  final VoidCallback onTap;
  final bool custom;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fill = hex == null ? null : colorFromHex(hex!);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: fill,
          gradient: fill == null
              ? const SweepGradient(
                  colors: [
                    Color(0xFFE53935),
                    Color(0xFFF9A825),
                    Color(0xFF43A047),
                    Color(0xFF1E88E5),
                    Color(0xFF8E24AA),
                    Color(0xFFE53935),
                  ],
                )
              : null,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.onSurface
                : Colors.black26,
            width: selected ? 3 : 1,
          ),
        ),
        child: custom
            ? Icon(
                Icons.colorize_rounded,
                size: size * 0.5,
                color: fill == null || fill.computeLuminance() < 0.45
                    ? Colors.white
                    : Colors.black87,
              )
            : null,
      ),
    );
  }
}

Color colorFromHex(String hex) {
  final raw = hex.replaceFirst('#', '');
  if (raw.length == 3) {
    final r = raw[0];
    final g = raw[1];
    final b = raw[2];
    return Color(int.parse('FF$r$r$g$g$b$b', radix: 16));
  }
  return Color(int.parse('FF${raw.padLeft(6, '0')}', radix: 16));
}

String hexFromColor(Color color) {
  final value = color.toARGB32() & 0xFFFFFF;
  return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
