import 'dart:async';

import 'package:flutter/material.dart';

import '../../features/rides/ride_stat_metric_card.dart';
import '../../features/routes/elevation_profile_chart.dart';
import '../../shell/map_chrome_insets.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import '../../widgets/chrome_fab.dart';
import 'detail_screen_style.dart';

/// Drives peek and scroll for a [MapDetailSheet].
class MapDetailSheetController {
  _MapDetailSheetState? _state;

  void peek() => _state?.peek();

  void _attach(_MapDetailSheetState state) => _state = state;

  void _detach(_MapDetailSheetState state) {
    if (_state == state) _state = null;
  }
}

/// Bottom drawer used by the route builder and by ride, route, and travel detail.
class MapDetailSheet extends StatefulWidget {
  const MapDetailSheet({
    super.key,
    required this.builder,
    this.onHeightChanged,
    this.controller,
    this.panelKey,
    this.handleKey,
  });

  final Widget Function(BuildContext context, ScrollController scroll) builder;
  final ValueChanged<double>? onHeightChanged;
  final MapDetailSheetController? controller;
  final Key? panelKey;
  final Key? handleKey;

  static const double maxFraction = 0.70;
  static const double handleHeight = 20;
  static const EdgeInsets overviewPadding = EdgeInsets.fromLTRB(16, 12, 16, 16);
  static const double overviewGap = DetailSectionCard.gap;
  static const double fitGap = 16;
  static const Duration extentAnimation = Duration(milliseconds: 280);
  static const double _statsSlack = 16;

  static double statsHeight(MediaQueryData media) {
    return TrackStatsGrid.heightForWidth(
      media.size.width - overviewPadding.horizontal,
    );
  }

  static double elevationCardHeight() {
    return DetailSectionCard.chromeHeight() + ElevationProfileChart.height;
  }

  static double _statsMinHeight(MediaQueryData media) {
    return handleHeight +
        overviewPadding.top +
        statsHeight(media) +
        _statsSlack +
        media.viewPadding.bottom;
  }

  static double minFractionFor(MediaQueryData media) {
    final height = media.size.height;
    if (height <= 0) return 0.08;
    return (_statsMinHeight(media) / height).clamp(0.08, maxFraction);
  }

  static double peekFractionFor(MediaQueryData media) {
    final height = media.size.height;
    if (height <= 0) return 0.4;
    final min = minFractionFor(media);
    final content =
        handleHeight +
        overviewPadding.vertical +
        statsHeight(media) +
        overviewGap +
        elevationCardHeight() +
        media.viewPadding.bottom;
    return (content / height).clamp(min, maxFraction);
  }

  static double minHeight(BuildContext context) {
    final media = MediaQuery.of(context);
    return minFractionFor(media) * media.size.height;
  }

  static double peekHeight(BuildContext context) {
    final media = MediaQuery.of(context);
    return peekFractionFor(media) * media.size.height;
  }

  static double fitBottomInsetFor(MediaQueryData media) =>
      peekFractionFor(media) * media.size.height + fitGap;

  @override
  State<MapDetailSheet> createState() => _MapDetailSheetState();
}

class _MapDetailSheetState extends State<MapDetailSheet> {
  final DraggableScrollableController _sheet = DraggableScrollableController();
  List<double> _snapSizes = const [];
  double? _snapMin;
  double? _snapPeek;

  List<double> _snapSizesFor(double min, double peek) {
    if (_snapMin == min && _snapPeek == peek) return _snapSizes;
    _snapMin = min;
    _snapPeek = peek;
    _snapSizes = [
      if ((peek - min).abs() > 0.02 && peek < MapDetailSheet.maxFraction) peek,
    ];
    return _snapSizes;
  }

  @override
  void initState() {
    super.initState();
    widget.controller?._attach(this);
    _sheet.addListener(_emitHeight);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _emitHeight();
    });
  }

  @override
  void didUpdateWidget(covariant MapDetailSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach(this);
      widget.controller?._attach(this);
    }
  }

  @override
  void dispose() {
    widget.controller?._detach(this);
    _sheet.removeListener(_emitHeight);
    _sheet.dispose();
    super.dispose();
  }

  void peek() {
    _animateTo(MapDetailSheet.peekFractionFor(MediaQuery.of(context)));
  }

  void _emitHeight() {
    if (!mounted || !_sheet.isAttached) return;
    final height = MediaQuery.sizeOf(context).height;
    if (height <= 0) return;
    widget.onHeightChanged?.call(_sheet.size * height);
  }

  void _animateTo(double fraction) {
    if (!_sheet.isAttached) return;
    final media = MediaQuery.of(context);
    final next = fraction.clamp(
      MapDetailSheet.minFractionFor(media),
      MapDetailSheet.maxFraction,
    );
    unawaited(() async {
      try {
        await _sheet.animateTo(
          next,
          duration: MapDetailSheet.extentAnimation,
          curve: Curves.easeOutCubic,
        );
      } catch (_) {}
    }());
  }

  void _nudgeSheet(double deltaDy) {
    if (!_sheet.isAttached) return;
    final media = MediaQuery.of(context);
    final height = media.size.height;
    if (height <= 0) return;
    final next = (_sheet.size - deltaDy / height).clamp(
      MapDetailSheet.minFractionFor(media),
      MapDetailSheet.maxFraction,
    );
    _sheet.jumpTo(next);
  }

  void _snapSheet() {
    if (!_sheet.isAttached) return;
    final media = MediaQuery.of(context);
    final min = MapDetailSheet.minFractionFor(media);
    final peek = MapDetailSheet.peekFractionFor(media);
    const max = MapDetailSheet.maxFraction;
    final size = _sheet.size;
    final targets = <double>[min, if ((peek - min).abs() > 0.02) peek, max];
    var best = targets.first;
    var bestDist = (size - best).abs();
    for (final target in targets.skip(1)) {
      final dist = (size - target).abs();
      if (dist < bestDist) {
        best = target;
        bestDist = dist;
      }
    }
    _animateTo(best);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final min = MapDetailSheet.minFractionFor(media);
    final peek = MapDetailSheet.peekFractionFor(media);
    final snapSizes = _snapSizesFor(min, peek);
    return DraggableScrollableSheet(
      controller: _sheet,
      minChildSize: min,
      initialChildSize: peek,
      maxChildSize: MapDetailSheet.maxFraction,
      snap: snapSizes.isNotEmpty,
      snapSizes: snapSizes.isEmpty ? null : snapSizes,
      shouldCloseOnMinExtent: false,
      builder: (context, scrollController) {
        return Material(
          key: widget.panelKey,
          color: Theme.of(context).scaffoldBackgroundColor,
          elevation: 8,
          shadowColor: Colors.black26,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerMove: (event) {
                  if (event.delta.dy.abs() < event.delta.dx.abs()) return;
                  _nudgeSheet(event.delta.dy);
                },
                onPointerUp: (_) => _snapSheet(),
                child: SizedBox(
                  key:
                      widget.handleKey ??
                      const ValueKey('map-detail-sheet-handle'),
                  width: double.infinity,
                  height: MapDetailSheet.handleHeight,
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: widget.builder(context, scrollController)),
            ],
          ),
        );
      },
    );
  }
}

/// One row in the ride overflow menu (add media, make route).
class DetailOverflowAction {
  const DetailOverflowAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.actionKey,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Key? actionKey;
}

/// Close sits at the top right. Recenter and an optional edit action sit above the drawer.
class DetailMapChrome extends StatefulWidget {
  const DetailMapChrome({
    super.key,
    required this.sheetHeight,
    required this.onRecenter,
    this.onClose,
    this.onEdit,
    this.editTooltip = 'Edit',
    this.editIcon = Icons.edit_rounded,
    this.overflowActions = const [],
  });

  final double sheetHeight;
  final VoidCallback onRecenter;
  final VoidCallback? onClose;
  final VoidCallback? onEdit;
  final String editTooltip;
  final IconData editIcon;
  final List<DetailOverflowAction> overflowActions;

  @override
  State<DetailMapChrome> createState() => _DetailMapChromeState();
}

class _DetailMapChromeState extends State<DetailMapChrome> {
  bool _overflowOpen = false;

  void _setOverflowOpen(bool open) {
    if (_overflowOpen == open) return;
    setState(() => _overflowOpen = open);
  }

  void _runOverflow(DetailOverflowAction action) {
    _setOverflowOpen(false);
    action.onTap();
  }

  @override
  void didUpdateWidget(covariant DetailMapChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.overflowActions.isEmpty && _overflowOpen) {
      _overflowOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final overflow = widget.overflowActions;
    return Stack(
      children: [
        if (_overflowOpen)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _setOverflowOpen(false),
            ),
          ),
        if (widget.onClose != null)
          Positioned(
            top: MapChromeInsets.dismissTop(context),
            right: MapChromeInsets.dismissRight,
            child: ChromeFab(
              heroTag: 'detail_dismiss',
              tooltip: 'Close',
              onPressed: widget.onClose,
              child: const Icon(Icons.close_rounded),
            ),
          ),
        Positioned(
          right: 12,
          bottom: MapChromeInsets.builderFabBottom(
            context,
            sheetHeight: widget.sheetHeight,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (_overflowOpen && overflow.isNotEmpty) ...[
                _OverflowMenu(actions: overflow, onSelect: _runOverflow),
                const SizedBox(width: 8),
              ],
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ChromeFab(
                    heroTag: 'detail_recenter',
                    tooltip: 'Center route',
                    tone: ChromeFabTone.warm,
                    onPressed: widget.onRecenter,
                    child: const Icon(Icons.visibility_rounded),
                  ),
                  if (widget.onEdit != null) ...[
                    const SizedBox(height: 8),
                    ChromeFab(
                      heroTag: 'detail_edit',
                      tooltip: widget.editTooltip,
                      tone: ChromeFabTone.warm,
                      onPressed: widget.onEdit,
                      child: Icon(widget.editIcon),
                    ),
                  ],
                  if (overflow.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ChromeFab(
                      key: const ValueKey('detail-overflow-fab'),
                      heroTag: 'detail_overflow',
                      tooltip: 'More',
                      tone: ChromeFabTone.warm,
                      active: _overflowOpen,
                      onPressed: () => _setOverflowOpen(!_overflowOpen),
                      child: const Icon(Icons.more_horiz_rounded),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OverflowMenu extends StatelessWidget {
  const _OverflowMenu({required this.actions, required this.onSelect});

  final List<DetailOverflowAction> actions;
  final ValueChanged<DetailOverflowAction> onSelect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: MapChromeDecorations.parchmentPanel(
          borderRadius: BorderRadius.circular(12),
        ),
        child: IntrinsicWidth(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final action in actions)
                  _OverflowRow(action: action, onTap: () => onSelect(action)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OverflowRow extends StatelessWidget {
  const _OverflowRow({required this.action, required this.onTap});

  final DetailOverflowAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: action.actionKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(action.icon, size: 18, color: MapChromeTheme.brownText),
            const SizedBox(width: 10),
            Text(
              action.label,
              style: const TextStyle(
                color: MapChromeTheme.brownText,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
