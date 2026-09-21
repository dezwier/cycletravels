import 'package:flutter/material.dart';

import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_theme.dart';
import 'route_builder_controller.dart';
import 'waypoint_insert.dart';

class RouteBuilderSettingsDrawer extends StatelessWidget {
  const RouteBuilderSettingsDrawer({
    super.key,
    required this.controller,
  });

  final RouteBuilderController controller;

  static Future<void> show(
    BuildContext context, {
    required RouteBuilderController controller,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss route settings',
      barrierColor: const Color(0x66000000),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.centerRight,
          child: RouteBuilderSettingsDrawer(controller: controller),
        );
      },
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        final offset = Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        );
        return SlideTransition(position: offset, child: child);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width < 420 ? size.width * 0.88 : 360.0;
    return Material(
      color: MapChromeTheme.parchment,
      elevation: 16,
      child: SizedBox(
        width: width,
        height: size.height,
        child: SafeArea(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Route settings',
                          style: TextStyle(
                            color: MapChromeTheme.brownText,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (controller.waypoints.isNotEmpty)
                        TextButton(
                          onPressed: controller.clear,
                          child: const Text('Clear'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _StatsRow(controller: controller),
                  const SizedBox(height: 16),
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
                  const SizedBox(height: 16),
                  const Text(
                    'Waypoints',
                    style: TextStyle(
                      color: MapChromeTheme.brownText,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (controller.waypoints.isEmpty)
                    Text(
                      'Tap the map to add waypoints',
                      style: TextStyle(
                        color: MapChromeTheme.brownText.withValues(alpha: 0.65),
                      ),
                    )
                  else
                    _WaypointList(controller: controller),
                ],
              );
            },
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
    const height = 20.0;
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
            fontSize: 12,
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
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }
    if (!controller.canPreview) {
      return const SizedBox(
        height: height,
        child: Text(
          'Tap to add a waypoint',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: MapChromeTheme.labelMuted,
            fontSize: 12,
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
          fontSize: 12,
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
          visualDensity: VisualDensity.compact,
          minVerticalPadding: 0,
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
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            onPressed: () => controller.removeAt(index),
          ),
        );
      },
    );
  }
}
