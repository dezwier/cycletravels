import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/themes/app_theme.dart';
import '../../theme/map_chrome_theme.dart';
import '../map/map_ride_info.dart';
import 'rides_filter.dart';
import 'rides_filter_store.dart';

class RidesFilterDrawer extends StatefulWidget {
  const RidesFilterDrawer({
    super.key,
    required this.filter,
    required this.facets,
    required this.onChanged,
  });

  final RidesFilter filter;
  final ActivityFacets facets;
  final ValueChanged<RidesFilter> onChanged;

  static Future<void> show(BuildContext context) async {
    final store = RidesFilterStore.instance;
    await store.ensureLoaded();
    unawaited(store.refreshFacets());
    if (!context.mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss filters',
      barrierColor: const Color(0x66000000),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.centerRight,
          child: ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              return RidesFilterDrawer(
                filter: store.filter,
                facets: store.facets,
                onChanged: store.setFilter,
              );
            },
          ),
        );
      },
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        final offset =
            Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            );
        return SlideTransition(position: offset, child: child);
      },
    );
  }

  @override
  State<RidesFilterDrawer> createState() => _RidesFilterDrawerState();
}

class _RidesFilterDrawerState extends State<RidesFilterDrawer> {
  late final TextEditingController _name;

  RidesFilter get filter => widget.filter;
  ActivityFacets get facets => widget.facets;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: filter.name);
  }

  @override
  void didUpdateWidget(covariant RidesFilterDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filter.name != filter.name && _name.text != filter.name) {
      _name.value = TextEditingValue(
        text: filter.name,
        selection: TextSelection.collapsed(offset: filter.name.length),
      );
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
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
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Filter rides',
                      style: TextStyle(
                        color: MapChromeTheme.brownText,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (filter.hasActiveFilters)
                    TextButton(
                      onPressed: () {
                        _name.clear();
                        widget.onChanged(const RidesFilter());
                      },
                      child: const Text('Reset'),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  hintText: 'Search ride names',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) =>
                    widget.onChanged(filter.copyWith(name: value)),
              ),
              const SizedBox(height: 20),
              _ChipFilter(
                title: 'Travels',
                emptyLabel: 'No travels yet',
                options: [
                  for (final story in facets.stories)
                    (id: story.id, label: story.title),
                ],
                selected: filter.storyIds,
                onChanged: (next) =>
                    widget.onChanged(filter.copyWith(storyIds: next)),
              ),
              const SizedBox(height: 20),
              _DateRange(
                filter: filter,
                facets: facets,
                onChanged: widget.onChanged,
              ),
              const SizedBox(height: 16),
              _DistanceRange(
                filter: filter,
                facets: facets,
                onChanged: widget.onChanged,
              ),
              const SizedBox(height: 16),
              _DurationRange(
                filter: filter,
                facets: facets,
                onChanged: widget.onChanged,
              ),
              const SizedBox(height: 20),
              _ChipFilter(
                title: 'Bike type',
                emptyLabel: 'No bike types yet',
                options: [
                  for (final sport in facets.sportTypes)
                    (
                      id: sport,
                      label: MapRideInfo.fromProperties({
                            'id': sport,
                            'sport_type': sport,
                          }).sportLabel ??
                          sport,
                    ),
                ],
                selected: filter.sportTypes,
                onChanged: (next) =>
                    widget.onChanged(filter.copyWith(sportTypes: next)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChipFilter extends StatelessWidget {
  const _ChipFilter({
    required this.title,
    required this.emptyLabel,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final String title;
  final String emptyLabel;
  final List<({String id, String label})> options;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: MapChromeTheme.brownText,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        if (options.isEmpty)
          Text(
            emptyLabel,
            style: TextStyle(
              color: MapChromeTheme.brownText.withValues(alpha: 0.65),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options)
                FilterChip(
                  label: Text(option.label),
                  selected: selected.contains(option.id),
                  selectedColor: AppTheme.darkGreen.withValues(alpha: 0.25),
                  onSelected: (isSelected) {
                    final next = {...selected};
                    if (isSelected) {
                      next.add(option.id);
                    } else {
                      next.remove(option.id);
                    }
                    onChanged(next);
                  },
                ),
            ],
          ),
      ],
    );
  }
}

class _DateRange extends StatelessWidget {
  const _DateRange({
    required this.filter,
    required this.facets,
    required this.onChanged,
  });

  final RidesFilter filter;
  final ActivityFacets facets;
  final ValueChanged<RidesFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final min = facets.minStartedAt;
    final max = facets.maxStartedAt;
    if (min == null || max == null) {
      return const _FacetLabel('Date', 'No dates yet');
    }
    final minMs = min.millisecondsSinceEpoch.toDouble();
    final maxMs = max.millisecondsSinceEpoch.toDouble();
    if (maxMs <= minMs) {
      return _FacetLabel('Date', DateFormat('d MMM y').format(min.toLocal()));
    }
    final start = (filter.startedAfter ?? min).millisecondsSinceEpoch
        .toDouble()
        .clamp(minMs, maxMs);
    final end = (filter.startedBefore ?? max).millisecondsSinceEpoch
        .toDouble()
        .clamp(minMs, maxMs);
    final values = RangeValues(
      start <= end ? start : minMs,
      start <= end ? end : maxMs,
    );
    return _RangeBlock(
      title: 'Date',
      subtitle:
          '${DateFormat('d MMM y').format(DateTime.fromMillisecondsSinceEpoch(values.start.round(), isUtc: true).toLocal())}'
          ' – '
          '${DateFormat('d MMM y').format(DateTime.fromMillisecondsSinceEpoch(values.end.round(), isUtc: true).toLocal())}',
      values: values,
      min: minMs,
      max: maxMs,
      onChanged: (next) {
        final after = DateTime.fromMillisecondsSinceEpoch(
          next.start.round(),
          isUtc: true,
        );
        final before = DateTime.fromMillisecondsSinceEpoch(
          next.end.round(),
          isUtc: true,
        );
        onChanged(
          filter.copyWith(
            startedAfter: (next.start - minMs).abs() < 1 ? null : after,
            startedBefore: (next.end - maxMs).abs() < 1 ? null : before,
            clearStartedAfter: (next.start - minMs).abs() < 1,
            clearStartedBefore: (next.end - maxMs).abs() < 1,
          ),
        );
      },
    );
  }
}

class _DistanceRange extends StatelessWidget {
  const _DistanceRange({
    required this.filter,
    required this.facets,
    required this.onChanged,
  });

  final RidesFilter filter;
  final ActivityFacets facets;
  final ValueChanged<RidesFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final minM = facets.minDistanceM ?? 0;
    final maxM = facets.maxDistanceM ?? 0;
    if (maxM <= 0) return const _FacetLabel('Distance', 'No distances yet');
    final minKm = (minM / 1000).clamp(0, 100000).toDouble();
    var maxKm = maxM / 1000;
    if (maxKm <= minKm) maxKm = minKm + 0.1;
    final start = ((filter.minDistanceM ?? minM) / 1000)
        .clamp(minKm, maxKm)
        .toDouble();
    final end = ((filter.maxDistanceM ?? maxM) / 1000)
        .clamp(minKm, maxKm)
        .toDouble();
    final values = RangeValues(
      start <= end ? start : minKm,
      start <= end ? end : maxKm,
    );
    return _RangeBlock(
      title: 'Distance',
      subtitle: '${_kmLabel(values.start)} – ${_kmLabel(values.end)}',
      values: values,
      min: minKm.toDouble(),
      max: maxKm.toDouble(),
      onChanged: (next) {
        onChanged(
          filter.copyWith(
            minDistanceM: (next.start - minKm).abs() < 0.05
                ? null
                : next.start * 1000,
            maxDistanceM: (next.end - maxKm).abs() < 0.05
                ? null
                : next.end * 1000,
            clearMinDistance: (next.start - minKm).abs() < 0.05,
            clearMaxDistance: (next.end - maxKm).abs() < 0.05,
          ),
        );
      },
    );
  }

  static String _kmLabel(double km) {
    if (km >= 10) return '${km.round()} km';
    return '${km.toStringAsFixed(1)} km';
  }
}

class _DurationRange extends StatelessWidget {
  const _DurationRange({
    required this.filter,
    required this.facets,
    required this.onChanged,
  });

  final RidesFilter filter;
  final ActivityFacets facets;
  final ValueChanged<RidesFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final minS = (facets.minDurationS ?? 0).toDouble();
    var maxS = (facets.maxDurationS ?? 0).toDouble();
    if (maxS <= 0) return const _FacetLabel('Duration', 'No durations yet');
    if (maxS <= minS) maxS = minS + 60;
    final start = (filter.minDurationS ?? minS)
        .toDouble()
        .clamp(minS, maxS)
        .toDouble();
    final end = (filter.maxDurationS ?? maxS)
        .toDouble()
        .clamp(minS, maxS)
        .toDouble();
    final values = RangeValues(
      start <= end ? start : minS,
      start <= end ? end : maxS,
    );
    return _RangeBlock(
      title: 'Duration',
      subtitle: '${_dur(values.start.round())} – ${_dur(values.end.round())}',
      values: values,
      min: minS,
      max: maxS,
      onChanged: (next) {
        onChanged(
          filter.copyWith(
            minDurationS: (next.start - minS).abs() < 1
                ? null
                : next.start.round(),
            maxDurationS: (next.end - maxS).abs() < 1 ? null : next.end.round(),
            clearMinDuration: (next.start - minS).abs() < 1,
            clearMaxDuration: (next.end - maxS).abs() < 1,
          ),
        );
      },
    );
  }

  static String _dur(int seconds) {
    return MapRideInfo(id: 'x', durationS: seconds).durationLabel ?? '0m';
  }
}

class _RangeBlock extends StatelessWidget {
  const _RangeBlock({
    required this.title,
    required this.subtitle,
    required this.values,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final RangeValues values;
  final double min;
  final double max;
  final ValueChanged<RangeValues> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: MapChromeTheme.brownText,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(
            color: MapChromeTheme.brownText.withValues(alpha: 0.7),
            fontSize: 12,
          ),
        ),
        RangeSlider(
          values: values,
          min: min,
          max: max,
          activeColor: AppTheme.darkGreen,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _FacetLabel extends StatelessWidget {
  const _FacetLabel(this.title, this.subtitle);

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: MapChromeTheme.brownText,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            color: MapChromeTheme.brownText.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }
}
