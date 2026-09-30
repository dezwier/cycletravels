import 'package:flutter/material.dart';

import '../widgets/overlay_chrome_button.dart';
import 'overlay_bottom_chrome.dart';
import 'shell_overlay_scope.dart';

export 'shell_overlay_scope.dart';

/// Fullscreen panel that hosts Profile, Community, Routes, Travels, Guides,
/// or Rides over the map.
class ShellOverlayPanel extends StatefulWidget {
  const ShellOverlayPanel({
    super.key,
    required this.onClose,
    required this.child,
    this.opaque = true,
    this.onCreate,
    this.actions,
    this.showBottomChrome = true,
  });

  final VoidCallback onClose;
  final Widget child;
  final bool opaque;
  final VoidCallback? onCreate;
  final List<Widget>? actions;
  final bool showBottomChrome;

  static double bottomChromeHeight(BuildContext context) =>
      OverlayBottomChrome.height(context);

  /// Scroll padding so list content can clear the Close strip.
  static double contentBottomInset(BuildContext context) =>
      bottomChromeHeight(context) + 24;

  @override
  State<ShellOverlayPanel> createState() => _ShellOverlayPanelState();
}

class _ShellOverlayPanelState extends State<ShellOverlayPanel> {
  final _coverChrome = ValueNotifier(false);

  @override
  void dispose() {
    _coverChrome.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chromeActions =
        widget.actions ??
        [
          if (widget.onCreate != null)
            OverlayChromeButton(
              onPressed: widget.onCreate!,
              icon: Icons.add_rounded,
              label: 'New',
            ),
          OverlayChromeButton(
            onPressed: widget.onClose,
            icon: Icons.close_rounded,
            label: 'Close',
          ),
        ];

    return ShellOverlayScope(
      onClose: widget.onClose,
      opaque: widget.opaque,
      coverChrome: _coverChrome,
      child: Material(
        color: widget.opaque
            ? theme.scaffoldBackgroundColor
            : Colors.transparent,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (!widget.opaque)
              const Positioned.fill(
                child: ColoredBox(color: Color(0x8A000000)),
              ),
            SafeArea(bottom: false, child: widget.child),
            if (widget.showBottomChrome)
              ValueListenableBuilder<bool>(
                valueListenable: _coverChrome,
                builder: (context, covered, _) {
                  if (covered) return const SizedBox.shrink();
                  return OverlayBottomChrome(actions: chromeActions);
                },
              ),
          ],
        ),
      ),
    );
  }
}
