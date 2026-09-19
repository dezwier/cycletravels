import 'package:flutter/material.dart';

/// Cycle Travels bike-and-globe mark.
class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.size = 80,
    this.transparent = true,
  });

  static const String assetOpaque = 'assets/images/logo.png';
  static const String assetTransparent = 'assets/images/logo_transparent.png';

  final double size;
  final bool transparent;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      transparent ? assetTransparent : assetOpaque,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}
