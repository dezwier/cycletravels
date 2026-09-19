import 'package:flutter/material.dart';

import '../widgets/overlay_chrome_button.dart';

/// Bottom action strip for overlay panels.
class OverlayBottomChrome extends StatelessWidget {
  const OverlayBottomChrome({super.key, required this.child, this.leading});

  final Widget child;
  final Widget? leading;

  static const double rowHeight = 88;
  static const double fadeExtra = 82;
  static const double _leadingGap = 16;

  static double height(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + rowHeight;

  static double fadeHeight(BuildContext context) => height(context) + fadeExtra;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;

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
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: _leadingGap),
                    ],
                    child,
                    if (leading != null) ...[
                      const SizedBox(width: _leadingGap),
                      const SizedBox(width: OverlayChromeButton.buttonSize + 8),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
