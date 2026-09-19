import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../theme/map_chrome_theme.dart';
import '../ride_stats.dart';
import 'year_filter_chips.dart';

const _monthStarts = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];
const _monthLabels = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const _leftPad = 36.0;
const _rightPad = 72.0;
const _topPad = 18.0;
const _bottomPad = 24.0;

class CumulativeKmChart extends StatefulWidget {
  const CumulativeKmChart({super.key, required this.charts});

  final RideCharts charts;

  @override
  State<CumulativeKmChart> createState() => _CumulativeKmChartState();
}

class _CumulativeKmChartState extends State<CumulativeKmChart> {
  late Set<int> _visible;
  double? _scrubDay;

  List<YearCumulative> get _allYears {
    return [...widget.charts.years]..sort((a, b) => b.year.compareTo(a.year));
  }

  int get _todayIndex => (widget.charts.todayDoy - 1).clamp(0, 364);

  double get _lineX => (_scrubDay ?? _todayIndex.toDouble()).clamp(0, 364);

  @override
  void initState() {
    super.initState();
    _visible = defaultVisibleChartYears(_allYears.map((year) => year.year));
  }

  @override
  void didUpdateWidget(covariant CumulativeKmChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    final years = _allYears.map((year) => year.year).toSet();
    if (years.isEmpty) {
      _visible = {};
      return;
    }
    final kept = _visible.intersection(years);
    _visible = kept.isEmpty ? defaultVisibleChartYears(years) : kept;
  }

  void _onChartTouch(FlTouchEvent event, LineTouchResponse? response) {
    if (!event.isInterestedForInteractions) {
      _snapBack();
      return;
    }
    final x = response?.touchChartCoordinate.dx;
    if (x == null || x.isNaN) return;
    final next = x.round().clamp(0, 364).toDouble();
    if (_scrubDay == next) return;
    setState(() => _scrubDay = next);
  }

  void _snapBack() {
    if (_scrubDay == null) return;
    setState(() => _scrubDay = null);
  }

  FlDotData _dotAtLine(Color color, {required bool includeToday}) {
    return FlDotData(
      show: true,
      checkToShowDot: (spot, bar) {
        if ((spot.x - _lineX).abs() >= 0.01) return false;
        if (includeToday) return true;
        return spot.x > _todayIndex;
      },
      getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
        radius: 3.8,
        color: Colors.white,
        strokeWidth: 2,
        strokeColor: color,
      ),
    );
  }

  List<FlSpot> _spots(YearCumulative year, int from, int to) {
    final spots = <FlSpot>[];
    final last = year.cumulativeKm.length - 1;
    if (last < 0) return spots;
    final start = from.clamp(0, last);
    final end = to.clamp(0, last);
    if (end < start) return spots;
    for (var d = start; d <= end; d++) {
      spots.add(FlSpot(d.toDouble(), year.cumulativeKm[d]));
    }
    return spots;
  }

  double _kmAt(YearCumulative year, int day) {
    if (year.cumulativeKm.isEmpty) return 0;
    final i = day.clamp(0, year.cumulativeKm.length - 1);
    return year.cumulativeKm[i];
  }

  @override
  Widget build(BuildContext context) {
    final years = _allYears;
    if (years.isEmpty) {
      return const SizedBox(
        height: 220,
        child: Center(
          child: Text(
            'Ride to see kilometres stack up by year',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final visibleYears = years
        .where((year) => _visible.contains(year.year))
        .toList();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final todayIndex = _todayIndex;
    final lineX = _lineX;
    final lineDay = lineX.round().clamp(0, 364);
    final currentYear = DateTime.now().year;
    final grey = isDark ? const Color(0x66FFFFFF) : const Color(0x66A0A0A0);

    var maxY = 0.0;
    for (final year in visibleYears) {
      for (final km in year.cumulativeKm) {
        if (km > maxY) maxY = km;
      }
    }
    maxY = maxY <= 0 ? 10 : maxY * 1.12;

    final bars = <LineChartBarData>[];
    for (final year in visibleYears) {
      final color = yearChartColor(year.year);
      final isCurrent = year.year == currentYear;
      final untilToday = _spots(year, 0, todayIndex);
      if (untilToday.length >= 2) {
        bars.add(
          LineChartBarData(
            spots: untilToday,
            isCurved: false,
            color: color,
            barWidth: isCurrent ? 2.6 : 1.7,
            dotData: _dotAtLine(color, includeToday: true),
            belowBarData: isCurrent
                ? BarAreaData(show: true, color: color.withValues(alpha: 0.08))
                : BarAreaData(show: false),
          ),
        );
      }
      if (!isCurrent) {
        final afterToday = _spots(year, todayIndex, 364);
        if (afterToday.length >= 2) {
          bars.add(
            LineChartBarData(
              spots: afterToday,
              isCurved: false,
              color: grey,
              barWidth: 1.3,
              dotData: _dotAtLine(color, includeToday: false),
              belowBarData: BarAreaData(show: false),
            ),
          );
        }
      }
    }

    final axisColor = isDark ? Colors.white38 : Colors.black38;
    final gridColor = isDark ? Colors.white12 : const Color(0x11000000);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: YearFilterChips(
            years: years.map((year) => year.year).toList(),
            selected: _visible,
            multi: true,
            onChanged: (next) => setState(() => _visible = next),
          ),
        ),
        SizedBox(
          height: 248,
          child: visibleYears.isEmpty
              ? const Center(child: Text('Select a year'))
              : MouseRegion(
                  onExit: (_) => _snapBack(),
                  child: Stack(
                    children: [
                      LineChart(
                        LineChartData(
                          minX: 0,
                          maxX: 364,
                          minY: 0,
                          maxY: maxY,
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: _niceInterval(maxY),
                            getDrawingHorizontalLine: (value) =>
                                FlLine(color: gridColor, strokeWidth: 1),
                          ),
                          borderData: FlBorderData(show: false),
                          extraLinesData: ExtraLinesData(
                            verticalLines: [
                              VerticalLine(
                                x: lineX,
                                color: MapChromeTheme.brownText.withValues(
                                  alpha: 0.45,
                                ),
                                strokeWidth: 1.2,
                                dashArray: const [5, 4],
                              ),
                            ],
                          ),
                          lineTouchData: LineTouchData(
                            enabled: true,
                            handleBuiltInTouches: false,
                            touchSpotThreshold: 9999,
                            touchCallback: _onChartTouch,
                            getTouchedSpotIndicator: (bar, spots) => spots
                                .map(
                                  (_) => TouchedSpotIndicatorData(
                                    const FlLine(
                                      color: Colors.transparent,
                                      strokeWidth: 0,
                                    ),
                                    const FlDotData(show: false),
                                  ),
                                )
                                .toList(),
                            touchTooltipData: LineTouchTooltipData(
                              getTooltipItems: (spots) =>
                                  List.filled(spots.length, null),
                            ),
                          ),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: _topPad,
                                getTitlesWidget: _hiddenTitle,
                              ),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: _rightPad,
                                getTitlesWidget: _hiddenTitle,
                              ),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: _leftPad,
                                interval: _niceInterval(maxY),
                                getTitlesWidget: (value, meta) {
                                  if (value <= 0 || value >= maxY) {
                                    return const SizedBox.shrink();
                                  }
                                  return Text(
                                    _compactKm(value),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: axisColor,
                                    ),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: _bottomPad,
                                interval: 1,
                                getTitlesWidget: (value, meta) {
                                  final idx = _monthStarts.indexOf(
                                    value.round(),
                                  );
                                  if (idx < 0) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      _monthLabels[idx],
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: axisColor,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          lineBarsData: bars,
                        ),
                        duration: Duration.zero,
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _ScrubOverlayPainter(
                              years: visibleYears,
                              lineX: lineX,
                              todayIndex: todayIndex,
                              currentYear: currentYear,
                              maxY: maxY,
                              isDark: isDark,
                              kmAt: _kmAt,
                              dayIndex: lineDay,
                              showDate: _scrubDay != null,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

Widget _hiddenTitle(double value, TitleMeta meta) => const SizedBox.shrink();

double _niceInterval(double maxY) {
  if (maxY <= 50) return 10;
  if (maxY <= 200) return 50;
  if (maxY <= 1000) return 200;
  if (maxY <= 5000) return 1000;
  return 2000;
}

String _compactKm(double km) {
  if (km >= 1000) return '${(km / 1000).toStringAsFixed(km >= 10000 ? 0 : 1)}k';
  return km.round().toString();
}

DateTime _dateForDay(int day) {
  final idx = day.clamp(0, 364);
  var month = 11;
  for (var i = _monthStarts.length - 1; i >= 0; i--) {
    if (idx >= _monthStarts[i]) {
      month = i;
      break;
    }
  }
  return DateTime(2001, month + 1, idx - _monthStarts[month] + 1);
}

class _ScrubOverlayPainter extends CustomPainter {
  _ScrubOverlayPainter({
    required this.years,
    required this.lineX,
    required this.todayIndex,
    required this.currentYear,
    required this.maxY,
    required this.isDark,
    required this.kmAt,
    required this.dayIndex,
    required this.showDate,
  });

  final List<YearCumulative> years;
  final double lineX;
  final int todayIndex;
  final int currentYear;
  final double maxY;
  final bool isDark;
  final double Function(YearCumulative year, int day) kmAt;
  final int dayIndex;
  final bool showDate;

  static final _kmFormat = NumberFormat('#,###');
  static final _dateFormat = DateFormat('d MMM');

  @override
  void paint(Canvas canvas, Size size) {
    final plotLeft = _leftPad;
    final plotRight = size.width - _rightPad;
    final plotTop = _topPad;
    final plotBottom = size.height - _bottomPad;
    final plotWidth = plotRight - plotLeft;
    final plotHeight = plotBottom - plotTop;
    if (plotWidth <= 0 || plotHeight <= 0 || maxY <= 0) return;

    final x = plotLeft + plotWidth * (lineX / 364);

    if (showDate) {
      final datePainter = TextPainter(
        text: TextSpan(
          text: _dateFormat.format(_dateForDay(dayIndex)),
          style: TextStyle(
            color: isDark ? Colors.white70 : MapChromeTheme.brownText,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      datePainter.paint(
        canvas,
        Offset(
          (x - datePainter.width / 2).clamp(
            plotLeft,
            plotRight - datePainter.width,
          ),
          1,
        ),
      );
    }

    final items = <_Label>[];
    for (final year in years) {
      final isCurrent = year.year == currentYear;
      if (isCurrent && dayIndex > todayIndex) continue;
      final km = kmAt(year, dayIndex);
      items.add(
        _Label(
          year: year.year,
          km: km,
          color: yearChartColor(year.year),
          y: plotTop + plotHeight * (1 - (km / maxY).clamp(0.0, 1.0)),
        ),
      );
    }
    items.sort((a, b) => a.y.compareTo(b.y));

    const minGap = 16.0;
    for (var i = 1; i < items.length; i++) {
      if (items[i].y - items[i - 1].y < minGap) {
        items[i].y = items[i - 1].y + minGap;
      }
    }
    if (items.isNotEmpty && items.last.y > plotBottom - 2) {
      final overflow = items.last.y - (plotBottom - 2);
      for (final item in items) {
        item.y -= overflow;
      }
    }

    for (final item in items) {
      final text = '${_kmFormat.format(item.km.round())} km  ${item.year}';
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: item.color,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final labelX = (x + 8).clamp(plotLeft, size.width - painter.width - 2);
      painter.paint(canvas, Offset(labelX, item.y - painter.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _ScrubOverlayPainter oldDelegate) {
    return oldDelegate.years != years ||
        oldDelegate.lineX != lineX ||
        oldDelegate.dayIndex != dayIndex ||
        oldDelegate.maxY != maxY ||
        oldDelegate.isDark != isDark ||
        oldDelegate.showDate != showDate;
  }
}

class _Label {
  _Label({
    required this.year,
    required this.km,
    required this.color,
    required this.y,
  });

  final int year;
  final double km;
  final Color color;
  double y;
}
