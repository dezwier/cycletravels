import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../ride_stats.dart';
import 'year_filter_chips.dart';

const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _weekdayWidth = 16.0;
const _monthHeight = 16.0;
const _rowGap = 12.0;
const _darkGreen = Color(0xFF355348);
const _lightGreen = Color(0xFFC5DCCF);
const _monthStarts = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];

int _monthDayIndex(int month, int day) {
  final d = month == 2 && day == 29 ? 28 : day;
  return _monthStarts[month - 1] + d - 1;
}

int _utcDayIndex(int year, int month, int day) {
  return DateTime.utc(year, month, day)
      .difference(DateTime.utc(year, 1, 1))
      .inDays;
}

int _daysInYear(int year) {
  return DateTime.utc(year + 1, 1, 1)
      .difference(DateTime.utc(year, 1, 1))
      .inDays;
}

class _HeatmapHalf {
  const _HeatmapHalf({
    required this.start,
    required this.cells,
    required this.pad,
    required this.weeks,
  });

  final DateTime start;
  final List<double?> cells;
  final int pad;
  final int weeks;
}

_HeatmapHalf _halfYear(
  DateTime yearStart,
  List<double?> cells, {
  required int fromMonth,
  required int toMonth,
}) {
  final year = yearStart.year;
  final start = DateTime(year, fromMonth, 1);
  final startIndex = _utcDayIndex(year, fromMonth, 1);
  final endIndex = _utcDayIndex(year, toMonth + 1, 0);
  final slice = <double?>[
    for (var i = startIndex; i <= endIndex; i++)
      i >= 0 && i < cells.length ? cells[i] : 0.0,
  ];
  final pad = start.weekday - DateTime.monday;
  final weeks = ((pad + slice.length) / 7).ceil().clamp(1, 28);
  return _HeatmapHalf(start: start, cells: slice, pad: pad, weeks: weeks);
}

RideHeatmapData _heatmapFromSeries(YearCumulative series) {
  final year = series.year;
  final start = DateTime(year, 1, 1);
  final days = _daysInYear(year);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return RideHeatmapData(
    year: year,
    start: start,
    cells: List<double?>.generate(days, (index) {
      final date = DateTime(year, 1, 1 + index);
      if (year == now.year && date.isAfter(today)) return null;
      final idx = _monthDayIndex(date.month, date.day);
      if (idx < 0 || idx >= series.cumulativeKm.length) return 0.0;
      final prev = idx == 0 ? 0.0 : series.cumulativeKm[idx - 1];
      final delta = series.cumulativeKm[idx] - prev;
      return delta > 0 ? delta : 0.0;
    }),
  );
}

class RideHeatmap extends StatefulWidget {
  const RideHeatmap({
    super.key,
    required this.series,
    this.heatmaps = const [],
  });

  final List<YearCumulative> series;
  final List<RideHeatmapData> heatmaps;

  @override
  State<RideHeatmap> createState() => _RideHeatmapState();
}

class _RideHeatmapState extends State<RideHeatmap> {
  late int _selectedYear;

  List<YearCumulative> get _series {
    return [...widget.series]..sort((a, b) => b.year.compareTo(a.year));
  }

  List<int> get _years {
    final years = {
      ..._series.map((row) => row.year),
      ...widget.heatmaps.map((row) => row.year),
    }.toList()..sort((a, b) => b.compareTo(a));
    return years;
  }

  RideHeatmapData _dataFor(int year) {
    YearCumulative? series;
    for (final row in _series) {
      if (row.year == year) {
        series = row;
        break;
      }
    }
    RideHeatmapData? api;
    for (final row in widget.heatmaps) {
      if (row.year == year && row.cells.isNotEmpty) {
        api = row;
        break;
      }
    }
    final fromSeries = _heatmapFromSeries(
      series ??
          YearCumulative(year: year, cumulativeKm: const [], kmAtToday: 0),
    );
    if (api == null) return fromSeries;
    final apiHasColor = api.cells.any((km) => km != null && km > 0);
    return apiHasColor ? api : fromSeries;
  }

  @override
  void initState() {
    super.initState();
    _selectedYear = _initialYear();
  }

  @override
  void didUpdateWidget(covariant RideHeatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_years.contains(_selectedYear)) {
      _selectedYear = _initialYear();
    }
  }

  int _initialYear() {
    final years = _years;
    final now = DateTime.now().year;
    if (years.contains(now)) return now;
    return years.isEmpty ? now : years.first;
  }

  @override
  Widget build(BuildContext context) {
    final years = _years;
    if (years.isEmpty) {
      return const SizedBox(
        height: 80,
        child: Center(child: Text('No rides yet')),
      );
    }

    final data = _dataFor(_selectedYear);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final yearStart = DateTime(data.start.year, 1, 1);
    final emptyGrey = isDark
        ? const Color(0xFF3A3A3A)
        : const Color(0xFFE6E6E6);
    final labelColor = isDark ? Colors.white54 : const Color(0xFF8A8A8A);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YearFilterChips(
          years: years,
          selected: {_selectedYear},
          multi: false,
          onChanged: (next) => setState(() => _selectedYear = next.first),
        ),
        const SizedBox(height: 12),
        if (data.cells.isEmpty)
          const SizedBox(
            height: 80,
            child: Center(child: Text('No rides this year')),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final first = _halfYear(
                yearStart,
                data.cells,
                fromMonth: 1,
                toMonth: 6,
              );
              final second = _halfYear(
                yearStart,
                data.cells,
                fromMonth: 7,
                toMonth: 12,
              );
              final weeks = first.weeks > second.weeks
                  ? first.weeks
                  : second.weeks;
              final available = constraints.maxWidth - _weekdayWidth;
              final pitch = available > 0 ? available / weeks : 10.0;
              final gap = pitch * 0.22;
              final cell = pitch - gap;
              final rowHeight = _monthHeight + 7 * (cell + gap);
              Widget row(_HeatmapHalf half) {
                return SizedBox(
                  width: constraints.maxWidth,
                  height: rowHeight,
                  child: CustomPaint(
                    painter: _HeatmapPainter(
                      start: half.start,
                      cells: half.cells,
                      pad: half.pad,
                      weeks: half.weeks,
                      cell: cell,
                      gap: gap,
                      emptyGrey: emptyGrey,
                      labelColor: labelColor,
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  row(first),
                  const SizedBox(height: _rowGap),
                  row(second),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _HeatmapPainter extends CustomPainter {
  _HeatmapPainter({
    required this.start,
    required this.cells,
    required this.pad,
    required this.weeks,
    required this.cell,
    required this.gap,
    required this.emptyGrey,
    required this.labelColor,
  });

  final DateTime start;
  final List<double?> cells;
  final int pad;
  final int weeks;
  final double cell;
  final double gap;
  final Color emptyGrey;
  final Color labelColor;

  static final _monthFormat = DateFormat('MMM');

  @override
  void paint(Canvas canvas, Size size) {
    final labelStyle = TextStyle(
      color: labelColor,
      fontSize: 10,
      fontWeight: FontWeight.w500,
      height: 1,
    );

    for (var weekday = 0; weekday < 7; weekday++) {
      final painter = TextPainter(
        text: TextSpan(text: _weekdays[weekday], style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final y =
          _monthHeight + weekday * (cell + gap) + (cell - painter.height) / 2;
      painter.paint(canvas, Offset(0, y));
    }

    final rrectRadius = Radius.circular(cell * 0.28);
    var lastMonth = 0;
    for (var week = 0; week < weeks; week++) {
      for (var weekday = 0; weekday < 7; weekday++) {
        final slot = week * 7 + weekday;
        final dayIndex = slot - pad;
        final inYear = dayIndex >= 0 && dayIndex < cells.length;
        final x = _weekdayWidth + week * (cell + gap);
        final y = _monthHeight + weekday * (cell + gap);
        if (!inYear) continue;

        final date = DateTime(start.year, start.month, start.day + dayIndex);
        if (date.year != start.year) continue;

        final km = cells[dayIndex];
        final color = _colorFor(km);
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, cell, cell),
          rrectRadius,
        );
        canvas.drawRRect(rect, Paint()..color = color);

        if (date.day == 1 && date.month != lastMonth) {
          lastMonth = date.month;
          final monthPainter = TextPainter(
            text: TextSpan(text: _monthFormat.format(date), style: labelStyle),
            textDirection: TextDirection.ltr,
          )..layout();
          monthPainter.paint(canvas, Offset(x, 0));
        }
      }
    }
  }

  Color _colorFor(double? km) {
    if (km == null || km <= 0) return emptyGrey;
    final t = (km / 100).clamp(0.0, 1.0);
    final eased = 0.18 + 0.82 * t;
    return Color.lerp(_lightGreen, _darkGreen, eased)!;
  }

  @override
  bool shouldRepaint(covariant _HeatmapPainter oldDelegate) {
    return oldDelegate.cells != cells ||
        oldDelegate.start != start ||
        oldDelegate.cell != cell ||
        oldDelegate.gap != gap ||
        oldDelegate.weeks != weeks ||
        oldDelegate.emptyGrey != emptyGrey ||
        oldDelegate.labelColor != labelColor;
  }
}
