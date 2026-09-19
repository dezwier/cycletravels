import 'package:flutter/material.dart';

const yearChartGreens = [
  Color(0xFF2C4A3C),
  Color(0xFF5E8B73),
  Color(0xFF8FB3A2),
  Color(0xFFA8C9B8),
  Color(0xFFC5DCCF),
];

Color yearChartColor(int year, {int? currentYear}) {
  final now = currentYear ?? DateTime.now().year;
  final age = (now - year).clamp(0, yearChartGreens.length - 1);
  return yearChartGreens[age];
}

Set<int> defaultVisibleChartYears(Iterable<int> years, {int? currentYear}) {
  final now = currentYear ?? DateTime.now().year;
  final list = years.toList();
  final recent = list.where((year) => year >= now - 3).toSet();
  if (recent.isNotEmpty) return recent;
  if (list.isEmpty) return {};
  return {list.first};
}

class YearFilterChips extends StatelessWidget {
  const YearFilterChips({
    super.key,
    required this.years,
    required this.selected,
    required this.multi,
    required this.onChanged,
  });

  final List<int> years;
  final Set<int> selected;
  final bool multi;
  final ValueChanged<Set<int>> onChanged;

  @override
  Widget build(BuildContext context) {
    if (years.isEmpty) return const SizedBox.shrink();
    final currentYear = DateTime.now().year;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < years.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            _YearChip(
              year: years[i],
              color: yearChartColor(years[i], currentYear: currentYear),
              selected: selected.contains(years[i]),
              onTap: () {
                if (multi) {
                  final next = {...selected};
                  if (next.contains(years[i])) {
                    if (next.length == 1) return;
                    next.remove(years[i]);
                  } else {
                    next.add(years[i]);
                  }
                  onChanged(next);
                } else {
                  onChanged({years[i]});
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _YearChip extends StatelessWidget {
  const _YearChip({
    required this.year,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final int year;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? color
                : (isDark ? Colors.white10 : const Color(0xFFF2F2F2)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? color
                  : (isDark ? Colors.white24 : const Color(0xFFD0D0D0)),
            ),
          ),
          child: Text(
            '$year',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1,
              color: selected
                  ? Colors.white
                  : (isDark ? Colors.white70 : const Color(0xFF5A5A5A)),
            ),
          ),
        ),
      ),
    );
  }
}
