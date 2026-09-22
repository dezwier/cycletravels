import 'package:flutter/material.dart';

import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import 'route_builder_controller.dart';

class RouteBuilderSettingsSheet extends StatelessWidget {
  const RouteBuilderSettingsSheet({super.key, required this.controller});

  final RouteBuilderController controller;

  static Future<void> show(
    BuildContext context,
    RouteBuilderController controller,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => RouteBuilderSettingsSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: MapChromeDecorations.parchmentPanel(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: MapChromeTheme.brownText.withValues(
                            alpha: 0.28,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Route settings',
                        style: TextStyle(
                          color: MapChromeTheme.brownText,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _PreferenceRow(
                      label: 'Surface',
                      leftLabel: 'Paved',
                      rightLabel: 'Unpaved',
                      value: controller.surface,
                      anyKey: const ValueKey('route-builder-surface-any'),
                      sliderKey: const ValueKey('route-builder-surface-slider'),
                      onChanged: controller.setSurface,
                    ),
                    _PreferenceRow(
                      label: 'Direct vs scenic',
                      leftLabel: 'Direct',
                      rightLabel: 'Scenic',
                      value: controller.directness,
                      anyKey: const ValueKey('route-builder-directness-any'),
                      sliderKey: const ValueKey(
                        'route-builder-directness-slider',
                      ),
                      onChanged: controller.setDirectness,
                    ),
                    _PreferenceRow(
                      label: 'Elevation',
                      leftLabel: 'Flatter',
                      rightLabel: 'Hillier',
                      value: controller.elevation,
                      anyKey: const ValueKey('route-builder-elevation-any'),
                      sliderKey: const ValueKey(
                        'route-builder-elevation-slider',
                      ),
                      onChanged: controller.setElevation,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PreferenceRow extends StatelessWidget {
  const _PreferenceRow({
    required this.label,
    required this.leftLabel,
    required this.rightLabel,
    required this.value,
    required this.anyKey,
    required this.sliderKey,
    required this.onChanged,
  });

  final String label;
  final String leftLabel;
  final String rightLabel;
  final double? value;
  final Key anyKey;
  final Key sliderKey;
  final ValueChanged<double?> onChanged;

  @override
  Widget build(BuildContext context) {
    final any = value == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: MapChromeTheme.brownText,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilterChip(
                key: anyKey,
                label: const Text('Any'),
                labelStyle: const TextStyle(fontSize: 11, height: 1),
                selected: any,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                onSelected: (selected) {
                  onChanged(selected ? null : 0.5);
                },
              ),
            ],
          ),
          if (!any)
            Row(
              children: [
                Text(
                  leftLabel,
                  style: TextStyle(
                    color: MapChromeTheme.brownText.withValues(alpha: 0.65),
                    fontSize: 10,
                  ),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      overlayShape: SliderComponentShape.noOverlay,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    child: Slider(
                      key: sliderKey,
                      value: value ?? 0.5,
                      onChanged: onChanged,
                    ),
                  ),
                ),
                Text(
                  rightLabel,
                  style: TextStyle(
                    color: MapChromeTheme.brownText.withValues(alpha: 0.65),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
