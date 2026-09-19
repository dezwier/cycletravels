import 'package:flutter/material.dart';

/// Bottom action strip for overlay panels.
class OverlayBottomChrome extends StatelessWidget {
  const OverlayBottomChrome({
    super.key,
    this.actions,
    this.child,
    this.leading,
  }) : assert(actions != null || child != null);

  /// Centered action buttons. When set, [leading] and [child] are ignored.
  final List<Widget>? actions;
  final Widget? child;
  final Widget? leading;

  static const double rowHeight = 88;
  static const double fadeExtra = 82;
  static const double _pairGap = 24;
  static const double _crowdGap = 12;

  static double height(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + rowHeight;

  static double fadeHeight(BuildContext context) => height(context) + fadeExtra;

  List<Widget> get _buttons {
    final custom = actions;
    if (custom != null && custom.isNotEmpty) return custom;
    return [
      if (leading != null) leading!,
      if (child != null) child!,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final buttons = _buttons;
    final gap = buttons.length > 2 ? _crowdGap : _pairGap;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: fadeHeight(context),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.78),
                      Colors.black.withValues(alpha: 0.42),
                      Colors.black.withValues(alpha: 0.0),
                    ],
                    stops: const [0.0, 0.42, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset + 2,
            child: SizedBox(
              height: rowHeight - 2,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < buttons.length; i++) ...[
                    if (i > 0) SizedBox(width: gap),
                    buttons[i],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
