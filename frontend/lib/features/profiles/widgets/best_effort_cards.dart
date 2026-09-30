import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../ride_stats.dart';

typedef RideOpener =
    void Function({
      required String id,
      String? name,
      DateTime? startedAt,
      double? distanceM,
      double? elevationM,
    });

class BestEffortCards extends StatelessWidget {
  const BestEffortCards({
    super.key,
    required this.efforts,
    required this.cardColor,
    required this.onOpen,
  });

  static const cardHeight = 62.0;
  static const gap = 8.0;
  static const slotHeight = cardHeight * 7 + gap * 6;

  final BestEfforts efforts;
  final Color cardColor;
  final RideOpener onOpen;

  @override
  Widget build(BuildContext context) {
    final cards = _cards();
    return Column(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: gap),
          cards[i],
        ],
      ],
    );
  }

  List<Widget> _cards() {
    final longest = efforts.longest;
    final biggest = efforts.biggest;
    final week = efforts.km7d;
    final month = efforts.km30d;
    return [
      _EffortCard(
        cardColor: cardColor,
        label: 'Longest ride',
        value: longest == null
            ? null
            : '${formatRideNumber(longest.distanceM / 1000)} km',
        date: longest?.startedAt,
        onTap: longest == null
            ? null
            : () => onOpen(
                id: longest.activityId,
                name: longest.name,
                startedAt: longest.startedAt,
                distanceM: longest.distanceM,
              ),
      ),
      _EffortCard(
        cardColor: cardColor,
        label: 'Biggest ride',
        value: biggest == null ? null : formatRideElevation(biggest.elevationM),
        date: biggest?.startedAt,
        onTap: biggest == null
            ? null
            : () => onOpen(
                id: biggest.activityId,
                name: biggest.name,
                startedAt: biggest.startedAt,
                elevationM: biggest.elevationM,
              ),
      ),
      _fastest('Fastest 20 km', efforts.fastest20k),
      _fastest('Fastest 50 km', efforts.fastest50k),
      _fastest('Fastest 100 km', efforts.fastest100k),
      _EffortCard(
        cardColor: cardColor,
        label: 'Most km in 7 days',
        value: week == null ? null : '${formatRideNumber(week.km)} km',
        date: week?.endedOn,
        onTap: week == null
            ? null
            : () => onOpen(
                id: week.activityId,
                name: week.name,
                startedAt: week.startedAt,
              ),
      ),
      _EffortCard(
        cardColor: cardColor,
        label: 'Most km in 30 days',
        value: month == null ? null : '${formatRideNumber(month.km)} km',
        date: month?.endedOn,
        onTap: month == null
            ? null
            : () => onOpen(
                id: month.activityId,
                name: month.name,
                startedAt: month.startedAt,
              ),
      ),
    ];
  }

  Widget _fastest(String label, FastestEffort? effort) {
    return _EffortCard(
      cardColor: cardColor,
      label: label,
      value: effort == null ? null : formatEffortClock(effort.elapsedS),
      date: effort?.startedAt,
      onTap: effort == null
          ? null
          : () => onOpen(
              id: effort.activityId,
              name: effort.name,
              startedAt: effort.startedAt,
            ),
    );
  }
}

class _EffortCard extends StatelessWidget {
  const _EffortCard({
    required this.cardColor,
    required this.label,
    required this.value,
    required this.date,
    required this.onTap,
  });

  final Color cardColor;
  final String label;
  final String? value;
  final DateTime? date;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme.bodyLarge?.color;
    final secondary = Theme.of(context).textTheme.bodySmall?.color;
    final dateLabel = date == null ? null : DateFormat('d MMM y').format(date!);
    return SizedBox(
      height: BestEffortCards.cardHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
              blurRadius: 16,
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: text,
                          ),
                        ),
                        if (dateLabel != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            dateLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: secondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    value ?? '—',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: value == null ? secondary : text,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: onTap == null ? Colors.transparent : secondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
