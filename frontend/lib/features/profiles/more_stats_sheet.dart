import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/widgets/pulse_placeholder.dart';
import '../map/map_ride_info.dart';
import '../rides/ride_list_tile.dart';
import 'exploration_stats.dart';
import 'more_stats_store.dart';
import 'ride_stats.dart';
import 'widgets/best_effort_cards.dart';
import 'widgets/cumulative_km_chart.dart';
import 'widgets/profile_world_section.dart';
import 'widgets/ride_evolution_chart.dart';
import 'widgets/ride_heatmap.dart';
import 'widgets/world_overview_map.dart';

/// Extra ride charts. The payload is cached until rides change.
class MoreStatsSheet extends StatefulWidget {
  const MoreStatsSheet({super.key, this.onClose, this.store});

  final VoidCallback? onClose;
  final MoreStatsStore? store;

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const MoreStatsSheet(),
    );
  }

  @override
  State<MoreStatsSheet> createState() => _MoreStatsSheetState();
}

class _MoreStatsSheetState extends State<MoreStatsSheet> {
  static const _chartSlot = 280.0;
  static const _heatmapSlot = 220.0;

  late final MoreStatsStore _store;
  BestEfforts? _efforts;
  List<EvolutionPoint> _evolution = const [];
  RideCharts? _charts;
  ExplorationStats? _exploration;
  var _shown = 0;
  var _highlightsFailed = false;
  var _chartsFailed = false;
  var _explorationFailed = false;

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? MoreStatsStore.instance;
    _store.addListener(_onStore);
    _apply(_store.raw);
    unawaited(_store.ensure());
  }

  @override
  void dispose() {
    _store.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    if (!mounted) return;
    setState(() => _apply(_store.raw));
  }

  void _apply(Map<String, dynamic>? raw) {
    if (raw == null) {
      if (_store.failed) {
        _highlightsFailed = true;
        _chartsFailed = true;
        _explorationFailed = true;
      }
      return;
    }
    final payload = RideStatsPayload.fromJson(raw);
    _efforts = payload.bestEfforts;
    _evolution = payload.evolution;
    _charts = payload.charts;
    _exploration = payload.exploration;
    _shown = 6;
    _highlightsFailed = false;
    _chartsFailed = false;
    _explorationFailed = false;
  }

  void _openRide({
    required String id,
    String? name,
    DateTime? startedAt,
    double? distanceM,
    double? elevationM,
  }) {
    final item = ActivityListItem(
      ride: MapRideInfo(
        id: id,
        name: name,
        startedAt: startedAt,
        distanceM: distanceM,
        elevationM: elevationM,
      ),
    );
    final embedded = widget.onClose != null;
    if (!embedded) Navigator.of(context).pop();
    TrackDetailRequest.show(item, isRoute: false, returnToProfile: embedded);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1C) : Colors.white;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Ride stats',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed:
                        widget.onClose ?? () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label(context, 'Best effort'),
                    const SizedBox(height: 8),
                    _effortSlot(
                      ready: _shown >= 1 && _efforts != null,
                      failed: _highlightsFailed,
                      child: _efforts == null
                          ? const SizedBox.shrink()
                          : BestEffortCards(
                              efforts: _efforts!,
                              cardColor: cardColor,
                              onOpen: _openRide,
                            ),
                    ),
                    const SizedBox(height: 22),
                    _label(context, 'Ride Evolution'),
                    const SizedBox(height: 8),
                    _chartSlotView(
                      ready: _shown >= 2 && _efforts != null,
                      failed: _highlightsFailed,
                      height: _chartSlot,
                      cardColor: cardColor,
                      isDark: isDark,
                      child: RideEvolutionChart(
                        points: _evolution,
                        onOpen: _openRide,
                      ),
                    ),
                    const SizedBox(height: 22),
                    _label(context, 'Kilometres by year'),
                    const SizedBox(height: 8),
                    _chartSlotView(
                      ready: _shown >= 3 && _charts != null,
                      failed: _chartsFailed,
                      height: _chartSlot,
                      cardColor: cardColor,
                      isDark: isDark,
                      child: _charts == null
                          ? const SizedBox.shrink()
                          : CumulativeKmChart(charts: _charts!),
                    ),
                    const SizedBox(height: 22),
                    _label(context, 'Activity'),
                    const SizedBox(height: 8),
                    _chartSlotView(
                      ready: _shown >= 4 && _charts != null,
                      failed: _chartsFailed,
                      height: _heatmapSlot,
                      cardColor: cardColor,
                      isDark: isDark,
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                      child: _charts == null
                          ? const SizedBox.shrink()
                          : RideHeatmap(
                              series: _charts!.years,
                              heatmaps: _charts!.heatmaps,
                            ),
                    ),
                    const SizedBox(height: 22),
                    _mapSlot(
                      ready: _shown >= 5 && _exploration != null,
                      failed: _explorationFailed,
                      child: _exploration == null
                          ? const SizedBox.shrink()
                          : ProfileWorldSections(
                              exploration: _exploration!,
                              only: WorldMapMode.countries,
                            ),
                    ),
                    const SizedBox(height: 22),
                    _mapSlot(
                      ready: _shown >= 6 && _exploration != null,
                      failed: _explorationFailed,
                      child: _exploration == null
                          ? const SizedBox.shrink()
                          : ProfileWorldSections(
                              exploration: _exploration!,
                              only: WorldMapMode.cells,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).textTheme.bodySmall?.color,
      ),
    );
  }

  Widget _effortSlot({
    required bool ready,
    required bool failed,
    required Widget child,
  }) {
    if (ready) return child;
    return SizedBox(
      height: BestEffortCards.slotHeight,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: failed
            ? _failedFill(
                Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF1C1C1C)
                    : Colors.white,
              )
            : const PulsePlaceholder.image(
                borderRadius: BorderRadius.all(Radius.circular(20)),
              ),
      ),
    );
  }

  Widget _chartSlotView({
    required bool ready,
    required bool failed,
    required double height,
    required Color cardColor,
    required bool isDark,
    required Widget child,
    EdgeInsets padding = const EdgeInsets.fromLTRB(8, 16, 8, 8),
  }) {
    if (ready) {
      return _cardShell(
        cardColor: cardColor,
        isDark: isDark,
        padding: padding,
        child: child,
      );
    }
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: failed
            ? _failedFill(cardColor)
            : const PulsePlaceholder.image(
                borderRadius: BorderRadius.all(Radius.circular(20)),
              ),
      ),
    );
  }

  Widget _mapSlot({
    required bool ready,
    required bool failed,
    required Widget child,
  }) {
    if (ready) return child;
    return AspectRatio(
      aspectRatio: 1 / WorldMapFrame.heightOverWidth,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: failed
            ? _failedFill(
                Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF1C1C1C)
                    : Colors.white,
              )
            : const PulsePlaceholder.map(
                borderRadius: BorderRadius.all(Radius.circular(20)),
              ),
      ),
    );
  }

  Widget _cardShell({
    required Color cardColor,
    required bool isDark,
    required EdgeInsets padding,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
            blurRadius: 16,
            offset: Offset.zero,
          ),
        ],
      ),
      padding: padding,
      child: child,
    );
  }

  Widget _failedFill(Color color) {
    return ColoredBox(
      color: color,
      child: const Center(child: Text('Could not load this chart')),
    );
  }
}
