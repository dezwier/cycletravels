import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/painting.dart';

import '../cache/app_cache.dart';

/// Keeps the signed-in rider's avatar decoded in Flutter's image cache.
///
/// The map HUD is hidden (not painted) while Profile is open. [Image.network]
/// drops its stream in that state, so the next map frame often flashes a
/// blank chip. Holding a listener here keeps the decode alive.
class ProfileAvatarCache {
  ProfileAvatarCache._();

  static String? _url;
  static ImageProvider? _provider;
  static ImageStream? _stream;
  static ImageStreamListener? _listener;

  static ImageProvider? get provider => _provider;

  static ImageProvider providerFor(String url) {
    retain(url);
    return _provider ??
        CachedNetworkImageProvider(url, cacheManager: AppCache.instance.images);
  }

  static void retain(String url) {
    if (url.isEmpty) {
      release();
      return;
    }
    if (_url == url && _provider != null && _listener != null) return;

    release();
    _url = url;
    _provider = CachedNetworkImageProvider(
      url,
      cacheManager: AppCache.instance.images,
    );
    final stream = _provider!.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (ImageInfo _, bool _) {},
      onError: (Object _, StackTrace? _) {},
    );
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  static void release() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
    _stream = null;
    _listener = null;
    _provider = null;
    _url = null;
  }
}
