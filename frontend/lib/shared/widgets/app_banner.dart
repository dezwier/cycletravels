import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';

/// Top-of-screen notice used instead of bottom snackbars.
class AppBanner {
  static OverlayEntry? _entry;
  static OverlayState? _host;

  static void bind(BuildContext context) {
    _host = Overlay.maybeOf(context, rootOverlay: true) ?? _host;
  }

  static void show(BuildContext context, String message) {
    final text = message.trim();
    if (text.isEmpty) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true) ?? _host;
    if (overlay == null) return;
    _host = overlay;
    hide();
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => _AppBannerCard(
        message: text,
        onDismissed: () {
          entry.remove();
          if (identical(_entry, entry)) _entry = null;
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  static void hide() {
    final entry = _entry;
    _entry = null;
    entry?.remove();
  }
}

class _AppBannerCard extends StatefulWidget {
  const _AppBannerCard({required this.message, required this.onDismissed});

  final String message;
  final VoidCallback onDismissed;

  @override
  State<_AppBannerCard> createState() => _AppBannerCardState();
}

class _AppBannerCardState extends State<_AppBannerCard> {
  static const _hold = Duration(milliseconds: 2400);
  static const _motion = Duration(milliseconds: 280);

  bool _visible = false;
  Timer? _holdTimer;
  Timer? _exitTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _visible = true);
      _holdTimer = Timer(_hold, _dismiss);
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _exitTimer?.cancel();
    super.dispose();
  }

  void _dismiss() {
    _holdTimer?.cancel();
    if (!mounted || !_visible) return;
    setState(() => _visible = false);
    _exitTimer = Timer(_motion, widget.onDismissed);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 10;
    return Positioned(
      top: top,
      left: 20,
      right: 20,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AnimatedSlide(
            duration: _motion,
            curve: _visible ? Curves.easeOutCubic : Curves.easeInCubic,
            offset: _visible ? Offset.zero : const Offset(0, -0.18),
            child: AnimatedOpacity(
              duration: _motion,
              curve: Curves.easeOut,
              opacity: _visible ? 1 : 0,
              child: GestureDetector(
                onTap: _dismiss,
                child: DecoratedBox(
                  decoration: MapChromeDecorations.parchmentPanel(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    child: Text(
                      widget.message,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: MapChromeTheme.brownText,
                        fontSize: 14,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
