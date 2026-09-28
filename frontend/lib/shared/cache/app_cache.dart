import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../widgets/pulse_placeholder.dart';
import 'json_disk_cache.dart';

/// App-wide JSON disk cache plus a shared image [CacheManager].
class AppCache {
  AppCache({JsonDiskCache? json, CacheManager? images})
    : json = json ?? JsonDiskCache(),
      _images = images;

  /// In-memory JSON store for tests. Images stay lazy until first use.
  factory AppCache.memory([Map<String, Map<String, dynamic>>? store]) {
    return AppCache(json: JsonDiskCache.memory(store));
  }

  static const imageCacheKey = 'cycleTravelsImages';
  static const stalePeriod = Duration(days: 30);
  static const maxNrOfCacheObjects = 200;

  static AppCache? _instance;
  static AppCache get instance => _instance ??= AppCache();
  static set instance(AppCache value) => _instance = value;

  final JsonDiskCache json;
  CacheManager? _images;
  final Map<String, Uint8List> _previewMemory = {};

  CacheManager get images {
    return _images ??= CacheManager(
      Config(
        imageCacheKey,
        stalePeriod: stalePeriod,
        maxNrOfCacheObjects: maxNrOfCacheObjects,
      ),
    );
  }

  Future<Map<String, dynamic>?> read(String key) => json.read(key);

  Future<void> write(String key, Map<String, dynamic> value) =>
      json.write(key, value);

  Future<void> delete(String key) => json.delete(key);

  Future<void> deletePrefix(String prefix) => json.deletePrefix(prefix);

  /// Finished ride-card preview, if it is already in memory for this session.
  Uint8List? peekPreview(String key) => _previewMemory[key];

  /// Disk-backed preview bytes. A hit is kept in memory so scrolling a card
  /// back into view does not read the file again.
  Future<Uint8List?> readPreview(String key) async {
    final memory = _previewMemory[key];
    if (memory != null) return memory;
    final stored = await read('ride-previews/$key');
    final png = stored?['png'];
    if (png is! String || png.isEmpty) return null;
    try {
      final bytes = base64Decode(png);
      _previewMemory[key] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> writePreview(String key, Uint8List bytes) {
    _previewMemory[key] = Uint8List.fromList(bytes);
    return write('ride-previews/$key', {'png': base64Encode(bytes)});
  }

  /// Drops every preview stored under [keyPrefix]. Used when a ride's images
  /// change or are deleted; other previews stay put.
  Future<void> deletePreviewPrefix(String keyPrefix) {
    _previewMemory.removeWhere(
      (key, _) => key == keyPrefix || key.startsWith('$keyPrefix/'),
    );
    return deletePrefix('ride-previews/$keyPrefix');
  }
}

class AppCachedImage extends StatelessWidget {
  const AppCachedImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.alignment = Alignment.center,
    this.errorWidget,
    this.placeholder,
    this.fadeInDuration,
  });

  final String imageUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Alignment alignment;
  final Widget Function(BuildContext context, String url, Object error)?
  errorWidget;
  final Widget Function(BuildContext context, String url)? placeholder;
  final Duration? fadeInDuration;

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: imageUrl,
      cacheManager: AppCache.instance.images,
      fit: fit,
      width: width,
      height: height,
      alignment: alignment,
      fadeInDuration: fadeInDuration ?? const Duration(milliseconds: 500),
      httpHeaders: const {'Accept': 'image/*'},
      errorWidget:
          errorWidget ??
          (context, url, error) => const PulsePlaceholder.image(),
      placeholder:
          placeholder ?? (context, url) => const PulsePlaceholder.image(),
    );
  }
}
