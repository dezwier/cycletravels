import 'package:flutter/material.dart';

import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import '../map/map_ride_info.dart';
import 'elevation_profile_chart.dart';
import 'route_builder_controller.dart';
import 'waypoint_insert.dart';

class RouteBuilderSheet extends StatelessWidget {
  const RouteBuilderSheet({super.key, required this.controller});

  final RouteBuilderController controller;

  static const double peekFraction = 0.25;
  static const double maxFraction = 0.80;

  static double peekHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height * peekFraction;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      minChildSize: peekFraction,
      initialChildSize: peekFraction,
      maxChildSize: maxFraction,
      builder: (context, _) {
        return Material(
          color: Colors.transparent,
          child: DecoratedBox(
            decoration: MapChromeDecorations.parchmentPanel(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: DefaultTabController(
              length: 3,
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: MapChromeTheme.brownText.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const TabBar(
                    labelColor: MapChromeTheme.brownText,
                    unselectedLabelColor: MapChromeTheme.labelMuted,
                    indicatorColor: MapChromeTheme.leather,
                    tabs: [
                      Tab(text: 'Overview'),
                      Tab(text: 'Waypoints'),
                      Tab(text: 'Settings'),
                    ],
                  ),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: controller,
                      builder: (context, _) {
                        return TabBarView(
                          children: [
                            _OverviewTab(controller: controller),
                            _WaypointsTab(controller: controller),
                            _SettingsTab(controller: controller),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.controller});

  final RouteBuilderController controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        _StatsGrid(controller: controller),
        const SizedBox(height: 12),
        ElevationProfileChart(
          samples: controller.elevationProfile,
          loading: controller.loading,
        ),
      ],
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.controller});

  final RouteBuilderController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.error != null && controller.error!.isNotEmpty) {
      return Text(
        controller.error!,
        style: const TextStyle(
          color: MapChromeTheme.leather,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    if (controller.loading) {
      return const SizedBox(
        height: _StatBadge.rowHeight,
        width: double.infinity,
        child: PulsePlaceholder.image(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      );
    }
    if (!controller.hasStart) {
      return const Text(
        'Tap the map to set a start',
        style: TextStyle(
          color: MapChromeTheme.labelMuted,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      );
    }
    if (!controller.canPreview) {
      return const Text(
        'Tap to add a waypoint',
        style: TextStyle(
          color: MapChromeTheme.labelMuted,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      );
    }
    final ride = MapRideInfo(
      id: 'preview',
      distanceM: controller.distanceM,
      durationS: controller.durationS,
      elevationM: controller.elevationM,
    );
    final loss = controller.elevationLossM;
    return SizedBox(
      height: _StatBadge.rowHeight,
      child: Row(
        children: [
          _StatBadge(
            icon: Icons.straighten_rounded,
            label: 'Distance',
            value: ride.distanceLabel ?? '—',
          ),
          const SizedBox(width: 6),
          _StatBadge(
            icon: Icons.schedule_rounded,
            label: 'Time',
            value: ride.durationLabel ?? '—',
          ),
          const SizedBox(width: 6),
          _StatBadge(
            icon: Icons.trending_up_rounded,
            label: 'Gain',
            value: ride.elevationLabel ?? '—',
          ),
          const SizedBox(width: 6),
          _StatBadge(
            icon: Icons.trending_down_rounded,
            label: 'Loss',
            value: loss != null && loss > 0 ? '${loss.round()} m' : '—',
          ),
        ],
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({
    required this.icon,
    required this.label,
    required this.value,
  });

  static const double rowHeight = 56;

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: MapChromeTheme.leather.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MapChromeTheme.parchmentEdge),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: MapChromeTheme.leather),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    color: MapChromeTheme.leather,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: MapChromeTheme.brownText.withValues(alpha: 0.65),
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaypointsTab extends StatelessWidget {
  const _WaypointsTab({required this.controller});

  final RouteBuilderController controller;

  @override
  Widget build(BuildContext context) {
    final waypoints = controller.waypoints;
    if (waypoints.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Text(
          'Tap the map to add waypoints',
          style: TextStyle(color: MapChromeTheme.labelMuted),
        ),
      );
    }
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
      buildDefaultDragHandles: true,
      itemCount: waypoints.length,
      onReorder: controller.reorder,
      itemBuilder: (context, index) {
        final point = waypoints[index];
        return ListTile(
          key: ValueKey('wp-$index-${point.lat}-${point.lng}'),
          dense: true,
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

class _SettingsTab extends StatelessWidget {
  const _SettingsTab({required this.controller});

  final RouteBuilderController controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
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
      ],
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
