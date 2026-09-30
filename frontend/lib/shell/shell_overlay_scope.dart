import 'package:flutter/material.dart';

/// Provides [onClose] / [opaque] to overlay children.
class ShellOverlayScope extends InheritedWidget {
  const ShellOverlayScope({
    super.key,
    required this.onClose,
    required this.opaque,
    required this.coverChrome,
    required super.child,
  });

  final VoidCallback onClose;
  final bool opaque;

  /// When true, the panel hides its bottom Close strip so a sheet can use
  /// that space.
  final ValueNotifier<bool> coverChrome;

  static ShellOverlayScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellOverlayScope>();

  static ShellOverlayScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'ShellOverlayScope not found');
    return scope!;
  }

  @override
  bool updateShouldNotify(ShellOverlayScope oldWidget) =>
      onClose != oldWidget.onClose ||
      opaque != oldWidget.opaque ||
      coverChrome != oldWidget.coverChrome;
}
