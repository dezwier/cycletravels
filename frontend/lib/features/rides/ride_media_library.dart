import 'dart:io';
import 'dart:typed_data';

import 'package:photo_manager/photo_manager.dart';

import 'ride_media_window.dart';

/// One photo or video the device library can hand to the ride picker.
class RideLibraryAsset {
  RideLibraryAsset({
    required this.id,
    required this.isVideo,
    required this.capturedAt,
    required this.duration,
    required this.loadThumbnail,
    required this.loadFile,
  });

  final String id;
  final bool isVideo;
  final DateTime capturedAt;
  final Duration duration;
  final Future<Uint8List?> Function() loadThumbnail;
  final Future<File?> Function() loadFile;
  Uint8List? thumbnail;
}

enum RideLibraryAccess { granted, denied }

/// Reads pictures and videos that fall inside a ride window.
abstract class RideMediaLibrary {
  Future<RideLibraryAccess> requestAccess();
  Future<List<RideLibraryAsset>> inWindow(RideMediaWindow window);
  Future<void> openSettings();
}

class PhotoRideMediaLibrary implements RideMediaLibrary {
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
      matched.add(
        RideLibraryAsset(
          id: asset.id,
          isVideo: asset.type == AssetType.video,
          capturedAt: captured,
          duration: asset.videoDuration,
          loadThumbnail: () => asset.thumbnailDataWithSize(
            const ThumbnailSize.square(400),
            quality: 80,
          ),
          loadFile: () => asset.originFile,
        ),
      );
    }
    matched.sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
    return matched;
  }
}
