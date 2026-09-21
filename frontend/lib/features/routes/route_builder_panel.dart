import 'package:flutter/material.dart';

import '../../shell/map_chrome_insets.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import 'route_builder_controller.dart';
import 'waypoint_insert.dart';

class RouteBuilderPanel extends StatelessWidget {
  const RouteBuilderPanel({
    super.key,
    required this.controller,
    required this.onDone,
  });

  final RouteBuilderController controller;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 16,
      right: 76,
      bottom: MapChromeInsets.fabBottom(context),
      child: Material(
        color: Colors.transparent,
        child: DecoratedBox(
          decoration: MapChromeDecorations.parchmentPanel(
            borderRadius: BorderRadius.circular(14),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.48,
            ),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Build a route',
                        style: TextStyle(
                          color: MapChromeTheme.brownText,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _StatsRow(controller: controller),
                      const SizedBox(height: 10),
                      _PreferenceRow(
                        label: 'Surface',
                        leftLabel: 'Paved',
                        rightLabel: 'Unpaved',
                        value: controller.surface,
                        dontMindKey: const ValueKey(
                          'route-builder-surface-dont-mind',
                        ),
                        sliderKey: const ValueKey(
                          'route-builder-surface-slider',
                        ),
                        onChanged: controller.setSurface,
                      ),
                      _PreferenceRow(
                        label: 'Directness vs scenery',
                        leftLabel: 'Direct',
                        rightLabel: 'Scenic',
                        value: controller.directness,
                        dontMindKey: const ValueKey(
                          'route-builder-directness-dont-mind',
                        ),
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
                        dontMindKey: const ValueKey(
                          'route-builder-elevation-dont-mind',
                        ),
                        sliderKey: const ValueKey(
                          'route-builder-elevation-slider',
                        ),
                        onChanged: controller.setElevation,
                      ),
                      if (controller.waypoints.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        _WaypointList(controller: controller),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          TextButton(
                            onPressed: controller.waypoints.isEmpty
                                ? null
                                : controller.clear,
                            child: const Text('Clear'),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: onDone,
                            child: const Text('Done'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.controller});

  final RouteBuilderController controller;

  @override
  Widget build(BuildContext context) {
    const height = 22.0;
    final error = controller.error;
    if (error != null && error.isNotEmpty) {
      return SizedBox(
        height: height,
        width: double.infinity,
        child: Text(
          error,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: MapChromeTheme.leather,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }
    if (controller.loading) {
      return const SizedBox(
        height: height,
        width: double.infinity,
        child: PulsePlaceholder.image(
          borderRadius: BorderRadius.all(Radius.circular(6)),
        ),
      );
    }
    if (!controller.hasStart) {
      return const SizedBox(
        height: height,
        child: Text(
          'Tap the map to set a start',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: MapChromeTheme.labelMuted,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }
    if (!controller.canPreview) {
      return const SizedBox(
        height: height,
        child: Text(
          'Tap to add the next waypoint',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: MapChromeTheme.labelMuted,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }
    final km = controller.distanceM;
    final climb = controller.elevationM;
    final parts = <String>[
      if (km != null && km > 0)
        km >= 10000
            ? '${(km / 1000).round()} km'
            : '${(km / 1000).toStringAsFixed(1)} km',
      if (climb != null && climb > 0) '${climb.round()} m',
    ];
    return SizedBox(
      height: height,
      child: Text(
        parts.isEmpty ? 'Route ready' : parts.join('  ·  '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: MapChromeTheme.leather,
          fontSize: 13,
          fontWeight: FontWeight.w600,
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
    required this.dontMindKey,
    required this.sliderKey,
    required this.onChanged,
  });

  final String label;
  final String leftLabel;
  final String rightLabel;
  final double? value;
  final Key dontMindKey;
  final Key sliderKey;
  final ValueChanged<double?> onChanged;

  @override
  Widget build(BuildContext context) {
    final dontMind = value == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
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
                key: dontMindKey,
                label: const Text("Don't mind"),
                selected: dontMind,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onSelected: (selected) {
                  onChanged(selected ? null : 0.5);
                },
              ),
            ],
          ),
          Row(
            children: [
              Text(
                leftLabel,
                style: TextStyle(
                  color: MapChromeTheme.brownText.withValues(alpha: 0.65),
                  fontSize: 11,
                ),
              ),
              Expanded(
                child: Slider(
                  key: sliderKey,
                  value: value ?? 0.5,
                  onChanged: dontMind ? null : onChanged,
                ),
              ),
              Text(
                rightLabel,
                style: TextStyle(
                  color: MapChromeTheme.brownText.withValues(alpha: 0.65),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WaypointList extends StatelessWidget {
  const _WaypointList({required this.controller});

  final RouteBuilderController controller;

  @override
  Widget build(BuildContext context) {
    final waypoints = controller.waypoints;
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: true,
      itemCount: waypoints.length,
      onReorder: controller.reorder,
      itemBuilder: (context, index) {
        final point = waypoints[index];
        return ListTile(
          key: ValueKey('wp-$index-${point.lat}-${point.lng}'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            waypointLabel(index, waypoints.length),
            style: const TextStyle(
              color: MapChromeTheme.brownText,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          trailing: IconButton(
            icon: const Icon(Icons.close, size: 18),
            tooltip: 'Remove waypoint',
            onPressed: () => controller.removeAt(index),
          ),
        );
      },
    );
  }
}
