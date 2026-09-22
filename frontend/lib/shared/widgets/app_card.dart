import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';

/// White (or dark) card with an even shadow on all sides.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.color,
    this.margin = EdgeInsets.zero,
    this.clipBehavior = Clip.none,
    this.shape,
  });

  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry margin;
  final Clip clipBehavior;
  final ShapeBorder? shape;

  @override
  Widget build(BuildContext context) {
    final resolvedShape =
        shape ??
        const RoundedRectangleBorder(borderRadius: AppTheme.cardRadius);
    final borderRadius = resolvedShape is RoundedRectangleBorder
        ? resolvedShape.borderRadius
        : AppTheme.cardRadius;

    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius.resolve(Directionality.of(context)),
          boxShadow: AppTheme.cardShadows(context),
        ),
        child: Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: color ?? AppTheme.cardFill(context),
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          clipBehavior: clipBehavior,
          shape: resolvedShape,
          child: child,
        ),
      ),
    );
  }
}
