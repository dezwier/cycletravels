import 'package:flutter/material.dart';

import '../widgets/overlay_chrome_button.dart';
import 'overlay_bottom_chrome.dart';
import 'shell_overlay_scope.dart';

export 'shell_overlay_scope.dart';

/// Fullscreen panel that hosts Profile, Community, Routes, Stories, or Guides
/// over the map.
class ShellOverlayPanel extends StatelessWidget {
  const ShellOverlayPanel({
    super.key,
    required this.onClose,
    required this.child,
    this.opaque = true,
  });

  final VoidCallback onClose;
  final Widget child;
  final bool opaque;

  static double bottomChromeHeight(BuildContext context) =>
      OverlayBottomChrome.height(context);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final extraBottom = OverlayBottomChrome.height(context);

    return ShellOverlayScope(
      onClose: onClose,
      opaque: opaque,
      child: Material(
        color: opaque ? theme.scaffoldBackgroundColor : Colors.transparent,
        child: MediaQuery(
          data: media.copyWith(
            padding: media.padding.copyWith(bottom: extraBottom),
            viewPadding: media.viewPadding.copyWith(bottom: extraBottom),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (!opaque)
                const Positioned.fill(
                  child: ColoredBox(color: Color(0x8A000000)),
                ),
              SafeArea(bottom: false, child: child),
              OverlayBottomChrome(
                child: OverlayChromeButton(
                  onPressed: onClose,
                  icon: Icons.close_rounded,
                  label: 'Close',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
