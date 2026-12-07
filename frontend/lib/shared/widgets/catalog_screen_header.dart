import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lfd_ui/lfd_ui.dart';

import '../../core/themes/app_theme.dart';
import 'detail_screen_style.dart';

final NumberFormat _catalogCount = NumberFormat('#,###', 'en_US');

/// "486 rides · 28,420 km · 1,412 h". Hours are omitted when [durationS] is null.
String catalogSummary({
  required int count,
  required double distanceM,
  required String singular,
  int? durationS,
}) {
  final noun = count == 1 ? singular : '${singular}s';
  final shown = count == 1 ? '1' : _catalogCount.format(count);
  final km = _catalogCount.format((distanceM / 1000).round());
  final lead = '$shown $noun · $km km';
  if (durationS == null) return lead;
  final hours = _catalogCount.format((durationS / 3600).round());
  return '$lead · $hours h';
}

class CatalogHeaderAction {
  const CatalogHeaderAction({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
    this.busy = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final bool busy;
}

/// Title, round actions, totals line, and a two-way tab for rides and routes.
class CatalogScreenHeader extends StatelessWidget {
  const CatalogScreenHeader({
    super.key,
    required this.title,
    required this.actions,
    required this.subtitle,
    required this.tabs,
    required this.selectedTab,
    required this.onTabChanged,
    this.subtitleLoading = false,
    this.trailing,
  });

  final String title;
  final List<CatalogHeaderAction> actions;
  final String subtitle;
  final bool subtitleLoading;
  final Widget? trailing;
  final List<String> tabs;
  final int selectedTab;
  final ValueChanged<int> onTabChanged;

  @override
  Widget build(BuildContext context) {
    final text = DetailScreenPalette.textColor(context);
    final muted = DetailScreenPalette.textSecondaryColor(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final track = isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE6E6E6);
    final dial = isDark ? const Color(0xFF333333) : Colors.white;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: text,
                    fontSize: 34,
                    height: 1.05,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                _Dial(
                  action: actions[i],
                  fill: dial,
                  iconColor: actions[i].color ?? text,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: subtitleLoading
                    ? const Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: 180,
                          height: 14,
                          child: PulsePlaceholder.image(
                            borderRadius: BorderRadius.all(Radius.circular(4)),
                          ),
                        ),
                      )
                    : Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: muted,
                          fontSize: 14,
                          height: 1.2,
                        ),
                      ),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ],
          ),
          const SizedBox(height: 14),
          DecoratedBox(
            decoration: BoxDecoration(
              color: track,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Row(
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    Expanded(
                      child: _Tab(
                        label: tabs[i],
                        selected: i == selectedTab,
                        onTap: () => onTabChanged(i),
                        text: text,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dial extends StatelessWidget {
  const _Dial({
    required this.action,
    required this.fill,
    required this.iconColor,
  });

  final CatalogHeaderAction action;
  final Color fill;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: fill,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: action.busy ? null : action.onPressed,
        child: SizedBox(
          width: 36,
          height: 36,
          child: action.busy
              ? Padding(
                  padding: const EdgeInsets.all(9),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: iconColor,
                  ),
                )
              : Icon(action.icon, size: 18, color: iconColor),
        ),
      ),
    );
    final tip = action.tooltip;
    if (tip == null) return button;
    return Tooltip(message: tip, child: button);
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.text,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color text;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppTheme.darkGreen : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? Colors.white : text,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
