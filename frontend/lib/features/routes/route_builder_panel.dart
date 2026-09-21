import 'package:flutter/material.dart';

import '../../shell/map_chrome_insets.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import 'route_builder_controller.dart';
import 'waypoint_insert.dart';

class RouteBuilderPanel extends StatefulWidget {
  const RouteBuilderPanel({
    super.key,
    required this.controller,
    required this.onDone,
  });

  final RouteBuilderController controller;
  final VoidCallback onDone;

  @override
  State<RouteBuilderPanel> createState() => _RouteBuilderPanelState();
}

class _RouteBuilderPanelState extends State<RouteBuilderPanel> {
  bool _expanded = true;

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
            borderRadius: BorderRadius.circular(12),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: _expanded
                  ? MediaQuery.sizeOf(context).height * 0.36
                  : 52,
            ),
            child: ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) {
                return _expanded ? _expandedBody() : _collapsedBar();
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _collapsedBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      child: Row(
        children: [
          Expanded(child: _StatsRow(controller: widget.controller)),
          _IconAction(
            tooltip: 'Expand',
            icon: Icons.expand_less,
            onPressed: () => setState(() => _expanded = true),
          ),
          _IconAction(
            tooltip: 'Done',
            icon: Icons.check,
            onPressed: widget.onDone,
          ),
        ],
      ),
    );
  }

  Widget _expandedBody() {
    final controller = widget.controller;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _StatsRow(controller: controller)),
              if (controller.waypoints.isNotEmpty)
                TextButton(
                  onPressed: controller.clear,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Clear'),
                ),
              _IconAction(
                tooltip: 'Minimize',
                icon: Icons.expand_more,
                onPressed: () => setState(() => _expanded = false),
              ),
              _IconAction(
                tooltip: 'Done',
                icon: Icons.check,
                onPressed: widget.onDone,
              ),
            ],
          ),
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
            sliderKey: const ValueKey('route-builder-directness-slider'),
            onChanged: controller.setDirectness,
          ),
          _PreferenceRow(
            label: 'Elevation',
            leftLabel: 'Flatter',
            rightLabel: 'Hillier',
            value: controller.elevation,
            anyKey: const ValueKey('route-builder-elevation-any'),
            sliderKey: const ValueKey('route-builder-elevation-slider'),
            onChanged: controller.setElevation,
          ),
          if (controller.waypoints.isNotEmpty)
            _WaypointList(controller: controller),
        ],
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 20, color: MapChromeTheme.brownText),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      onPressed: onPressed,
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
      padding: const EdgeInsets.only(top: 2),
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
                    fontSize: 12,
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
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 88),
      child: ReorderableListView.builder(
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
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.close, size: 16),
              tooltip: 'Remove waypoint',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              onPressed: () => controller.removeAt(index),
            ),
          );
        },
      ),
    );
  }
}
