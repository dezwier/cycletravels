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
const _topPad = 10.0;
const _bottomPad = 24.0;

class CumulativeKmChart extends StatefulWidget {
  const CumulativeKmChart({super.key, required this.charts});

  final RideCharts charts;

  @override
  State<CumulativeKmChart> createState() => _CumulativeKmChartState();
}

class _CumulativeKmChartState extends State<CumulativeKmChart> {
  late Set<int> _visible;

  List<YearCumulative> get _allYears {
    return [...widget.charts.years]..sort((a, b) => b.year.compareTo(a.year));
  }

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
    final todayX = (widget.charts.todayDoy - 1).clamp(0, 364).toDouble();
    var maxY = 0.0;
    for (final year in visibleYears) {
      for (final km in year.cumulativeKm) {
        if (km > maxY) maxY = km;
      }
    }
    maxY = maxY <= 0 ? 10 : maxY * 1.12;

    final bars = <LineChartBarData>[
      for (final year in visibleYears)
        LineChartBarData(
          spots: [
            for (var d = 0; d < year.cumulativeKm.length && d < 365; d++)
              FlSpot(d.toDouble(), year.cumulativeKm[d]),
          ],
          isCurved: false,
          color: yearChartColor(year.year),
          barWidth: year.year == DateTime.now().year ? 2.6 : 1.7,
          dotData: const FlDotData(show: false),
          belowBarData: year.year == DateTime.now().year
              ? BarAreaData(
                  show: true,
                  color: yearChartColor(year.year).withValues(alpha: 0.08),
                )
              : BarAreaData(show: false),
        ),
    ];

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
          height: 240,
          child: visibleYears.isEmpty
              ? const Center(child: Text('Select a year'))
              : Stack(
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
                              x: todayX,
                              color: MapChromeTheme.brownText.withValues(
                                alpha: 0.45,
                              ),
                              strokeWidth: 1.2,
                              dashArray: const [5, 4],
                            ),
                          ],
                        ),
                        lineTouchData: const LineTouchData(enabled: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: false,
                              reservedSize: _topPad,
                            ),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: false,
                              reservedSize: _rightPad,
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
                                final idx = _monthStarts.indexOf(value.round());
                                if (idx < 0) return const SizedBox.shrink();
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
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _TodayLabelsPainter(
                            years: visibleYears,
                            todayX: todayX,
                            maxY: maxY,
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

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

class _TodayLabelsPainter extends CustomPainter {
  _TodayLabelsPainter({
    required this.years,
    required this.todayX,
    required this.maxY,
    required this.isDark,
  });

  final List<YearCumulative> years;
  final double todayX;
  final double maxY;
  final bool isDark;

  static final _kmFormat = NumberFormat('#,###');

  @override
  void paint(Canvas canvas, Size size) {
    final plotLeft = _leftPad;
    final plotRight = size.width - _rightPad;
    final plotTop = _topPad;
    final plotBottom = size.height - _bottomPad;
    final plotWidth = plotRight - plotLeft;
    final plotHeight = plotBottom - plotTop;
    if (plotWidth <= 0 || plotHeight <= 0 || maxY <= 0) return;

    final x = plotLeft + plotWidth * (todayX / 364);

    final items = <_Label>[
      for (final year in years)
        _Label(
          year: year.year,
          km: year.kmAtToday,
          color: yearChartColor(year.year),
          y:
              plotTop +
              plotHeight * (1 - (year.kmAtToday / maxY).clamp(0.0, 1.0)),
        ),
    ]..sort((a, b) => a.y.compareTo(b.y));

    const minGap = 16.0;
    for (var i = 1; i < items.length; i++) {
      if (items[i].y - items[i - 1].y < minGap) {
        items[i].y = items[i - 1].y + minGap;
      }
    }
    if (items.isNotEmpty && items.last.y > plotBottom - 2) {
      var overflow = items.last.y - (plotBottom - 2);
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
      final labelX = (x + 6).clamp(plotLeft, size.width - painter.width - 2);
      painter.paint(canvas, Offset(labelX, item.y - painter.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _TodayLabelsPainter oldDelegate) {
    return oldDelegate.years != years ||
        oldDelegate.todayX != todayX ||
        oldDelegate.maxY != maxY ||
        oldDelegate.isDark != isDark;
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
