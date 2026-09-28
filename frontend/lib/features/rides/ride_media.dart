import 'dart:io';
import 'dart:typed_data';

/// One photo or video on a ride, either still uploading or already stored.
class RideMediaRecord {
  const RideMediaRecord({
    required this.activityId,
    required this.kind,
    required this.capturedAt,
    this.localId,
    this.serverId,
    this.localPath,
    this.url,
    this.thumbPath,
    this.sourceId,
    this.sortOrder = 0,
    this.pending = false,
    this.failed = false,
  });

  final String activityId;
  final String kind;
  final DateTime capturedAt;
  final String? localId;
  final String? serverId;
  final String? localPath;
  final String? url;
  final String? thumbPath;
  final String? sourceId;
  final int sortOrder;
  final bool pending;
  final bool failed;

  String get id => serverId ?? localId ?? '';

  bool get isVideo => kind == 'video';

  RideMediaRecord copyWith({
    String? localId,
    String? serverId,
    String? localPath,
    String? url,
    String? thumbPath,
    String? sourceId,
    int? sortOrder,
    bool? pending,
    bool? failed,
    bool clearLocalPath = false,
  }) {
    return RideMediaRecord(
      activityId: activityId,
      kind: kind,
      capturedAt: capturedAt,
      localId: localId ?? this.localId,
      serverId: serverId ?? this.serverId,
      localPath: clearLocalPath ? null : (localPath ?? this.localPath),
      url: url ?? this.url,
      thumbPath: thumbPath ?? this.thumbPath,
      sourceId: sourceId ?? this.sourceId,
      sortOrder: sortOrder ?? this.sortOrder,
      pending: pending ?? this.pending,
      failed: failed ?? this.failed,
    );
  }
}

int compareRideMedia(RideMediaRecord a, RideMediaRecord b) {
  final byOrder = a.sortOrder.compareTo(b.sortOrder);
  if (byOrder != 0) return byOrder;
  final byTime = a.capturedAt.compareTo(b.capturedAt);
  if (byTime != 0) return byTime;
  return a.id.compareTo(b.id);
}

List<T> reorderRideMedia<T>(List<T> items, int oldIndex, int newIndex) {
  final next = List<T>.from(items);
  var dest = newIndex;
  if (dest > oldIndex) dest -= 1;
  final item = next.removeAt(oldIndex);
  next.insert(dest, item);
  return next;
}

/// A library file the user chose to attach to a ride.
class RideMediaDraft {
  const RideMediaDraft({
    required this.source,
    required this.kind,
    required this.capturedAt,
    this.thumbnail,
    this.sourceId,
    this.sortOrder = 0,
  });

  final File source;
  final String kind;
  final DateTime capturedAt;
  final Uint8List? thumbnail;
  final String? sourceId;
  final int sortOrder;
}
