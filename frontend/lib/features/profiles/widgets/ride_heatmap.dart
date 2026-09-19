import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../ride_stats.dart';
import 'year_filter_chips.dart';

const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _cell = 11.0;
const _gap = 3.2;
const _weekdayWidth = 16.0;
const _monthHeight = 18.0;
const _darkGreen = Color(0xFF355348);
const _lightGreen = Color(0xFFC5DCCF);

class RideHeatmap extends StatefulWidget {
  const RideHeatmap({super.key, required this.heatmaps});

  final List<RideHeatmapData> heatmaps;

  @override
  State<RideHeatmap> createState() => _RideHeatmapState();
}

class _RideHeatmapState extends State<RideHeatmap> {
  late int _selectedYear;

  List<RideHeatmapData> get _heatmaps {
    return [...widget.heatmaps]..sort((a, b) => b.year.compareTo(a.year));
  }

  @override
  void initState() {
    super.initState();
    _selectedYear = _initialYear();
  }

  @override
  void didUpdateWidget(covariant RideHeatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final years = _heatmaps.map((row) => row.year).toSet();
    if (!years.contains(_selectedYear)) {
      _selectedYear = _initialYear();
    }
  }

  int _initialYear() {
    final years = _heatmaps.map((row) => row.year).toList();
    final now = DateTime.now().year;
    if (years.contains(now)) return now;
    return years.isEmpty ? now : years.first;
  }

  @override
  Widget build(BuildContext context) {
    final heatmaps = _heatmaps;
    if (heatmaps.isEmpty) {
      return const SizedBox(
        height: 80,
        child: Center(child: Text('No rides this year')),
      );
    }

    final data = heatmaps.firstWhere(
      (row) => row.year == _selectedYear,
      orElse: () => heatmaps.first,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final start = DateTime(data.start.year, data.start.month, data.start.day);
    final pad = start.weekday - DateTime.monday;
    final weeks = ((pad + data.cells.length) / 7).ceil().clamp(1, 54);
    final emptyGrey = isDark
        ? const Color(0xFF3A3A3A)
        : const Color(0xFFE6E6E6);
    final labelColor = isDark ? Colors.white54 : const Color(0xFF8A8A8A);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YearFilterChips(
          years: heatmaps.map((row) => row.year).toList(),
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
              final minCell = 9.0;
              final maxCell = 13.0;
              final available = constraints.maxWidth - _weekdayWidth;
              final fitted = available > 0 ? (available / weeks) - _gap : _cell;
              final cell = fitted.clamp(minCell, maxCell);
              final gridWidth = _weekdayWidth + weeks * (cell + _gap);
              final gridHeight = _monthHeight + 7 * (cell + _gap);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: gridWidth,
                  height: gridHeight,
                  child: CustomPaint(
                    size: Size(gridWidth, gridHeight),
                    painter: _HeatmapPainter(
                      start: start,
                      cells: data.cells,
                      pad: pad,
                      weeks: weeks,
                      cell: cell,
                      gap: _gap,
                      emptyGrey: emptyGrey,
                      labelColor: labelColor,
                    ),
                  ),
                ),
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

        final km = cells[dayIndex];
        final color = _colorFor(km);
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, cell, cell),
          rrectRadius,
        );
        canvas.drawRRect(rect, Paint()..color = color);

        final date = start.add(Duration(days: dayIndex));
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
    final t = (km / 50).clamp(0.0, 1.0);
    final eased = 0.18 + 0.82 * t;
    return Color.lerp(_lightGreen, _darkGreen, eased)!;
  }

  @override
  bool shouldRepaint(covariant _HeatmapPainter oldDelegate) {
    return oldDelegate.cells != cells ||
        oldDelegate.start != start ||
        oldDelegate.cell != cell ||
        oldDelegate.emptyGrey != emptyGrey ||
        oldDelegate.labelColor != labelColor;
  }
}
