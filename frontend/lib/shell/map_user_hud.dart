import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../shared/services/profile_avatar_cache.dart';
import '../theme/map_chrome_decorations.dart';
import '../theme/map_chrome_theme.dart';
import '../widgets/brand_logo.dart';

/// Top-left map profile chip: avatar, name, subtitle, optional km.
class MapUserHud extends StatelessWidget {
  const MapUserHud({super.key, required this.onTap, this.profile});

  final VoidCallback onTap;
  final Map<String, dynamic>? profile;

  static final _kmFormat = NumberFormat('#,###');

  @override
  Widget build(BuildContext context) {
    final imageUrl = (profile?['image_url'] as String?) ?? '';
    final name = _displayName(profile);
    final subtitle = _subtitle(profile);
    final kmLabel = _kmLabel(profile);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _Avatar(imageUrl: imageUrl),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFF8F4EC),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    fontFamily: MapChromeTheme.serifFont,
                    height: 1.15,
                    shadows: [
                      Shadow(
                        color: Color(0xCC000000),
                        blurRadius: 6,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    fontFamily: MapChromeTheme.serifFont,
                    height: 1.15,
                    shadows: const [
                      Shadow(
                        color: Color(0xAA000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
                if (kmLabel != null) ...[
                  const SizedBox(height: 5),
                  Text.rich(
                    TextSpan(
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 8,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                        letterSpacing: 0.15,
                        shadows: const [
                          Shadow(
                            color: Color(0xAA000000),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      children: [
                        TextSpan(text: kmLabel),
                        const TextSpan(
                          text: ' km',
                          style: TextStyle(color: MapChromeTheme.gold),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _displayName(Map<String, dynamic>? profile) {
    if (profile == null) return 'Guest';
    final fullName = (profile['full_name'] as String?)?.trim() ?? '';
    if (fullName.isNotEmpty) return _titleCase(fullName);
    final user = (profile['user'] as String?)?.trim() ?? '';
    if (user.isNotEmpty) return _titleCase(user);
    return 'Guest';
  }

  static String _subtitle(Map<String, dynamic>? profile) {
    if (profile == null) return 'Sign in';
    final location = (profile['location'] as String?)?.trim() ?? '';
    if (location.isNotEmpty) return location;
    final user = (profile['user'] as String?)?.trim() ?? '';
    if (user.isNotEmpty) return user;
    return 'Cyclist';
  }

  static String? _kmLabel(Map<String, dynamic>? profile) {
    if (profile == null) return null;
    final value = profile['km_ridden'];
    if (value == null) return null;
    final km = value is num ? value.toDouble() : double.tryParse('$value');
    if (km == null || km <= 0) return null;
    return _kmFormat.format(km.round());
  }

  static String _titleCase(String name) {
    return name
        .split(RegExp(r'\s+'))
        .map((word) {
          if (word.isEmpty) return word;
          return '${word[0].toUpperCase()}${word.substring(1)}';
        })
        .join(' ');
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.imageUrl});

  final String imageUrl;

  static const double _size = 58;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _size,
      height: _size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: MapChromeTheme.parchment,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const SizedBox.expand(),
          ),
          const Positioned.fill(
            child: CustomPaint(painter: BrassRimPainter(rimFraction: 0.08)),
          ),
          Padding(
            padding: const EdgeInsets.all(4.0),
            child: ClipOval(
              child: imageUrl.isNotEmpty
                  ? Image(
                      image: ProfileAvatarCache.providerFor(imageUrl),
                      fit: BoxFit.cover,
                      width: _size,
                      height: _size,
                      gaplessPlayback: true,
                      errorBuilder: (context, _, _) => _fallback(),
                    )
                  : _fallback(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallback() {
    return const ColoredBox(
      color: MapChromeTheme.parchment,
      child: Padding(padding: EdgeInsets.all(4), child: BrandLogo(size: 50)),
    );
  }
}
