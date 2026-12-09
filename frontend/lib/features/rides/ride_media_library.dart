import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_manager/photo_manager.dart';

import 'ride_media_window.dart';

/// Longest side of a picker preview, in pixels.
const int rideMediaPreviewMaxSide = 1600;

/// Thumbnail pixel size that keeps [width] and [height].
ThumbnailSize rideMediaPreviewSize(int width, int height) {
  if (width <= 0 || height <= 0) return const ThumbnailSize(1200, 1600);
  final long = math.max(width, height);
  if (long <= rideMediaPreviewMaxSide) return ThumbnailSize(width, height);
  final scale = rideMediaPreviewMaxSide / long;
  return ThumbnailSize(
    math.max(1, (width * scale).round()),
    math.max(1, (height * scale).round()),
  );
}

/// Width divided by height. Portrait phone media is the fallback.
double rideMediaAspectRatio(int width, int height) {
  if (width <= 0 || height <= 0) return 3 / 4;
  return width / height;
}

/// One photo or video the device library can hand to the ride picker.
class RideLibraryAsset {
  RideLibraryAsset({
    required this.id,
    required this.isVideo,
    required this.capturedAt,
    required this.duration,
    required this.width,
    required this.height,
    required this.loadThumbnail,
    required this.loadFile,
  });

  final String id;
  final bool isVideo;
  final DateTime capturedAt;
  final Duration duration;
  final int width;
  final int height;
  final Future<Uint8List?> Function() loadThumbnail;
  final Future<File?> Function() loadFile;
  Uint8List? thumbnail;

  double get aspectRatio => rideMediaAspectRatio(width, height);
}

enum RideLibraryAccess { granted, denied }

/// Reads pictures and videos that fall inside a ride window.
abstract class RideMediaLibrary {
  /// The device's library: the whole gallery on iOS; on Android the system
  /// photo picker, so the app needs no READ_MEDIA_* permission (Play policy).
  factory RideMediaLibrary.device() =>
      defaultTargetPlatform == TargetPlatform.android
          ? PickerRideMediaLibrary()
          : PhotoRideMediaLibrary();

  Future<RideLibraryAccess> requestAccess();
  Future<List<RideLibraryAsset>> inWindow(RideMediaWindow window);
  Future<void> openSettings();

  /// True when the rider chose the items themselves (the system picker):
  /// they come back selected, and nothing is filtered by time.
  bool get userPicked => false;
}

class PhotoRideMediaLibrary implements RideMediaLibrary {
  @override
  bool get userPicked => false;

  @override
  Future<RideLibraryAccess> requestAccess() async {
    final permission = await PhotoManager.requestPermissionExtend();
    if (permission.hasAccess) return RideLibraryAccess.granted;
    return RideLibraryAccess.denied;
  }

  @override
  Future<void> openSettings() => PhotoManager.openSetting();

  @override
  Future<List<RideLibraryAsset>> inWindow(RideMediaWindow window) async {
    final filter = FilterOptionGroup(
      createTimeCond: DateTimeCond(
        min: window.start,
        max: window.end.add(const Duration(seconds: 1)),
      ),
      orders: const [OrderOption(type: OrderOptionType.createDate, asc: true)],
    );
    final paths = await PhotoManager.getAssetPathList(
      type: RequestType.common,
      hasAll: true,
      onlyAll: true,
      filterOption: filter,
    );
    if (paths.isEmpty) return const [];
    final count = await paths.first.assetCountAsync;
    if (count <= 0) return const [];
    final end = count > 500 ? 500 : count;
    final assets = await paths.first.getAssetListRange(start: 0, end: end);
    final matched = <RideLibraryAsset>[];
    final seen = <String>{};
    for (final asset in assets) {
      if (!seen.add(asset.id)) continue;
      if (asset.type != AssetType.image && asset.type != AssetType.video) {
        continue;
      }
      final captured = asset.createDateTime;
      if (!window.contains(captured)) continue;
      final width = asset.orientatedWidth;
      final height = asset.orientatedHeight;
      matched.add(
        RideLibraryAsset(
          id: asset.id,
          isVideo: asset.type == AssetType.video,
          capturedAt: captured,
          duration: asset.videoDuration,
          width: width,
          height: height,
          loadThumbnail: () => _previewBytes(asset, width, height),
          loadFile: () => asset.originFile,
        ),
      );
    }
    matched.sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
    return matched;
  }

  Future<Uint8List?> _previewBytes(AssetEntity asset, int width, int height) {
    final size = rideMediaPreviewSize(width, height);
    final option = Platform.isIOS || Platform.isMacOS
        ? ThumbnailOption.ios(
            size: size,
            quality: 90,
            resizeMode: ResizeMode.exact,
            resizeContentMode: ResizeContentMode.fit,
          )
        : ThumbnailOption(size: size, quality: 90);
    return asset.thumbnailDataWithOption(option);
  }
}

/// Android: the rider picks photos and videos in the system photo picker,
/// which needs no permission. The picker gives no capture time, so items are
/// dated from the ride's start, one second apart, in the order picked.
class PickerRideMediaLibrary implements RideMediaLibrary {
  PickerRideMediaLibrary({Future<List<XFile>> Function()? pick})
    : _pick = pick ?? (() => ImagePicker().pickMultipleMedia());

  final Future<List<XFile>> Function() _pick;

  @override
  bool get userPicked => true;

  @override
  Future<RideLibraryAccess> requestAccess() async => RideLibraryAccess.granted;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<RideLibraryAsset>> inWindow(RideMediaWindow window) async {
    final picked = await _pick();
    return [
      for (var i = 0; i < picked.length; i++)
        pickedRideAsset(picked[i], window.start.add(Duration(seconds: i))),
    ];
  }
}

const _videoExtensions = {'mp4', 'mov', 'm4v', '3gp', 'webm', 'mkv'};

/// A picked file as a library item captured at [capturedAt].
RideLibraryAsset pickedRideAsset(XFile file, DateTime capturedAt) {
  final name = file.name.isNotEmpty ? file.name : file.path;
  final dot = name.lastIndexOf('.');
  final extension = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  final isVideo =
      (file.mimeType?.startsWith('video/') ?? false) ||
      _videoExtensions.contains(extension);
  return RideLibraryAsset(
    id: 'picked:${file.path}',
    isVideo: isVideo,
    capturedAt: capturedAt,
    duration: Duration.zero,
    width: 0,
    height: 0,
    loadThumbnail: () async => isVideo ? null : await file.readAsBytes(),
    loadFile: () async => File(file.path),
  );
}
