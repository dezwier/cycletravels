import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/cache/app_cache.dart';
import '../../shared/services/activity_media_api_service.dart';
import 'ride_media.dart';

class _PendingUpload {
  _PendingUpload({
    required this.localId,
    required this.activityId,
    required this.kind,
    required this.capturedAt,
    required this.fileName,
    this.thumbName,
    this.sourceId,
    this.sortOrder = 0,
    this.failed = false,
  });

  final String localId;
  final String activityId;
  final String kind;
  final DateTime capturedAt;
  final String fileName;
  final String? thumbName;
  final String? sourceId;
  int sortOrder;
  bool failed;
  bool cancelled = false;

  Map<String, dynamic> toJson() {
    return {
      'localId': localId,
      'activityId': activityId,
      'kind': kind,
      'capturedAt': capturedAt.toUtc().toIso8601String(),
      'fileName': fileName,
      if (thumbName != null) 'thumbName': thumbName,
      if (sourceId != null) 'sourceId': sourceId,
      'sortOrder': sortOrder,
      'failed': failed,
    };
  }

  static _PendingUpload? fromJson(Map<String, dynamic> json) {
    final captured = DateTime.tryParse('${json['capturedAt'] ?? ''}');
    final localId = '${json['localId'] ?? ''}';
    final activityId = '${json['activityId'] ?? ''}';
    final fileName = '${json['fileName'] ?? ''}';
    if (localId.isEmpty || activityId.isEmpty || fileName.isEmpty) return null;
    return _PendingUpload(
      localId: localId,
      activityId: activityId,
      kind: '${json['kind'] ?? 'image'}',
      capturedAt: (captured ?? DateTime.fromMillisecondsSinceEpoch(0))
          .toLocal(),
      fileName: fileName,
      thumbName: json['thumbName'] as String?,
      sourceId: RideMediaStore._optionalText(json['sourceId']),
      sortOrder: RideMediaStore._sortOrder(json['sortOrder']),
      failed: json['failed'] == true,
    );
  }
}

/// Copies chosen media into app storage and uploads it while the app runs.
class RideMediaStore extends ChangeNotifier {
  RideMediaStore({
    ActivityMediaApi? api,
    SharedPreferences? prefs,
    Directory? directory,
  }) : _api = api ?? ActivityMediaApi(),
       _prefs = prefs,
       _dir = directory;

  static const pendingKey = 'ride_media_pending_v1';
  static const thumbsKey = 'ride_media_thumbs_v1';

  static RideMediaStore instance = RideMediaStore();

  final ActivityMediaApi _api;
  SharedPreferences? _prefs;
  Directory? _dir;
  final List<_PendingUpload> _pending = [];
  final Map<String, String> _thumbs = {};
  final Map<String, List<RideMediaRecord>> _visible = {};
  final Map<String, double> _progress = {};
  final Set<String> _attempted = {};
  final Random _random = Random();
  bool _loaded = false;
  bool _pumping = false;
  bool _pumpAgain = false;
  DateTime? _progressTick;

  List<RideMediaRecord> forActivity(String activityId) {
    final items = [...?_visible[activityId]];
    items.sort(compareRideMedia);
    return items;
  }

  /// True once this ride's media has been loaded or a local upload exists.
  bool hasSnapshot(String activityId) => _visible.containsKey(activityId);

  double progressFor(String? localId) {
    if (localId == null) return 0;
    return _progress[localId] ?? 0;
  }

  Future<void> resume() async {
    await _ensureReady();
    if (!_loaded) {
      _loaded = true;
      _pending.addAll(_readPending());
      _thumbs.addAll(_readThumbs());
      _seedPending();
    }
    for (final item in _pending) {
      item.failed = false;
      _attempted.remove(item.localId);
    }
    _seedPending();
    notifyListeners();
    await _pump();
  }

  Future<void> refresh(String activityId) async {
    await _ensureReady();
    if (!_loaded) {
      _loaded = true;
      _pending.addAll(_readPending());
      _thumbs.addAll(_readThumbs());
    }
    _visible[activityId] = _merged(activityId, [
      for (final item in _visible[activityId] ?? const <RideMediaRecord>[])
        if (!item.pending) item,
    ]);
    notifyListeners();
    List<RideMediaRecord> remote = const [];
    try {
      remote = await _api.list(activityId);
    } catch (_) {
      remote = [
        for (final item in _visible[activityId] ?? const <RideMediaRecord>[])
          if (!item.pending) item,
      ];
    }
    _visible[activityId] = _merged(activityId, remote);
    notifyListeners();
  }

  Future<void> enqueue(String activityId, List<RideMediaDraft> drafts) async {
    if (drafts.isEmpty) return;
    await _ensureReady();
    if (!_loaded) {
      _loaded = true;
      _pending.addAll(_readPending());
      _thumbs.addAll(_readThumbs());
    }
    for (final draft in drafts) {
      final pending = await _copy(activityId, draft);
      if (pending == null) continue;
      _pending.add(pending);
      _upsert(_recordFor(pending));
    }
    await _persist();
    notifyListeners();
    _dropCoverCache(activityId);
    unawaited(_pump());
  }

  Future<void> reorder(String activityId, List<String> orderedIds) async {
    if (orderedIds.isEmpty) return;
    await _ensureReady();
    final list = _visible[activityId];
    if (list == null || list.isEmpty) return;
    final byId = {for (final item in list) item.id: item};
    final next = <RideMediaRecord>[];
    for (var index = 0; index < orderedIds.length; index++) {
      final item = byId.remove(orderedIds[index]);
      if (item == null) continue;
      next.add(item.copyWith(sortOrder: index));
    }
    var index = next.length;
    for (final item in list) {
      if (!byId.containsKey(item.id)) continue;
      next.add(item.copyWith(sortOrder: index));
      index += 1;
    }
    _visible[activityId] = next;
    for (final pending in _pending) {
      if (pending.activityId != activityId) continue;
      for (final item in next) {
        if (item.localId != pending.localId) continue;
        pending.sortOrder = item.sortOrder;
        break;
      }
    }
    await _persist();
    notifyListeners();
    _dropCoverCache(activityId);
    await _pushOrder(activityId);
  }

  Future<void> remove(RideMediaRecord record) async {
    await _ensureReady();
    if (!_loaded) {
      _loaded = true;
      _pending.addAll(_readPending());
      _thumbs.addAll(_readThumbs());
    }
    final localId = record.localId;
    if (localId != null) {
      final pending = _pending
          .where((item) => item.localId == localId)
          .toList();
      for (final item in pending) {
        item.cancelled = true;
      }
      _pending.removeWhere((item) => item.localId == localId);
      _progress.remove(localId);
      final inFlight = pending.any((item) => _attempted.contains(item.localId));
      if (!inFlight) {
        _attempted.remove(localId);
        for (final item in pending) {
          _deleteFile(item.fileName);
          _deleteFile(item.thumbName);
        }
      }
      _visible[record.activityId]?.removeWhere(
        (item) => item.localId == localId,
      );
    }
    final serverId = record.serverId;
    if (serverId != null && serverId.isNotEmpty) {
      await _api.delete(activityId: record.activityId, mediaId: serverId);
      _thumbs.remove(serverId);
      _visible[record.activityId]?.removeWhere(
        (item) => item.serverId == serverId,
      );
    }
    await _persist();
    notifyListeners();
    _dropCoverCache(record.activityId);
    unawaited(_forgetRemoteImage(record.url));
    _evictLocalImage(record.localPath);
    _evictLocalImage(record.thumbPath);
  }

  void _dropCoverCache(String activityId) {
    unawaited(AppCache.instance.deletePreviewPrefix('$activityId/still'));
  }

  Future<void> _pushOrder(String activityId) async {
    final items = forActivity(activityId);
    if (items.any((item) => item.pending)) return;
    final ids = [
      for (final item in items)
        if (item.serverId != null && item.serverId!.isNotEmpty) item.serverId!,
    ];
    if (ids.length < 2) return;
    try {
      await _api.reorder(activityId: activityId, ids: ids);
    } catch (_) {}
  }

  Future<void> _forgetRemoteImage(String? url) async {
    final value = url?.trim();
    if (value == null || value.isEmpty) return;
    try {
      await AppCache.instance.images.removeFile(absoluteMediaUrl(value));
    } catch (_) {}
  }

  void _evictLocalImage(String? path) {
    if (path == null || path.isEmpty) return;
    PaintingBinding.instance.imageCache.evict(FileImage(File(path)));
  }

  Future<void> _ensureReady() async {
    _prefs ??= await SharedPreferences.getInstance();
    if (_dir == null) {
      final root = await getApplicationSupportDirectory();
      _dir = Directory('${root.path}/ride_media');
    }
    if (!_dir!.existsSync()) {
      await _dir!.create(recursive: true);
    }
  }

  List<RideMediaRecord> _merged(
    String activityId,
    List<RideMediaRecord> remote,
  ) {
    final items = [
      for (final item in remote) _withStoredThumb(item),
      for (final pending in _pending)
        if (pending.activityId == activityId) _recordFor(pending),
    ];
    items.sort(compareRideMedia);
    return items;
  }

  void _seedPending() {
    final ids = _pending.map((item) => item.activityId).toSet();
    for (final activityId in ids) {
      _visible[activityId] = _merged(activityId, [
        for (final item in _visible[activityId] ?? const <RideMediaRecord>[])
          if (!item.pending) item,
      ]);
    }
  }

  RideMediaRecord _withStoredThumb(RideMediaRecord record) {
    final serverId = record.serverId;
    final name = serverId == null ? null : _thumbs[serverId];
    final dir = _dir;
    if (name == null || dir == null) return record;
    return record.copyWith(thumbPath: '${dir.path}/$name');
  }

  RideMediaRecord _recordFor(_PendingUpload pending) {
    final dir = _dir!;
    return RideMediaRecord(
      activityId: pending.activityId,
      kind: pending.kind,
      capturedAt: pending.capturedAt,
      localId: pending.localId,
      localPath: '${dir.path}/${pending.fileName}',
      thumbPath: pending.thumbName == null
          ? null
          : '${dir.path}/${pending.thumbName}',
      sourceId: pending.sourceId,
      sortOrder: pending.sortOrder,
      pending: true,
      failed: pending.failed,
    );
  }

  void _upsert(RideMediaRecord record) {
    final list = _visible.putIfAbsent(record.activityId, () => []);
    list.removeWhere((item) => item.localId == record.localId && item.pending);
    list.add(record);
    list.sort(compareRideMedia);
  }

  Future<_PendingUpload?> _copy(String activityId, RideMediaDraft draft) async {
    final ext = _extension(draft.source.path, draft.kind);
    if (!_allowed(ext)) return null;
    final localId = _id();
    final fileName = '$localId$ext';
    final dest = File('${_dir!.path}/$fileName');
    await draft.source.copy(dest.path);
    String? thumbName;
    final bytes = draft.thumbnail;
    if (bytes != null && bytes.isNotEmpty) {
      thumbName = '$localId.thumb.jpg';
      await File('${_dir!.path}/$thumbName').writeAsBytes(bytes, flush: true);
    }
    return _PendingUpload(
      localId: localId,
      activityId: activityId,
      kind: draft.kind,
      capturedAt: draft.capturedAt,
      fileName: fileName,
      thumbName: thumbName,
      sourceId: draft.sourceId,
      sortOrder: draft.sortOrder,
    );
  }

  Future<void> _pump() async {
    if (_pumping) {
      _pumpAgain = true;
      return;
    }
    _pumping = true;
    try {
      do {
        _pumpAgain = false;
        while (true) {
          final next = _next();
          if (next == null) break;
          _attempted.add(next.localId);
          await _uploadOne(next);
        }
      } while (_pumpAgain);
    } finally {
      _pumping = false;
    }
  }

  _PendingUpload? _next() {
    for (final item in _pending) {
      if (item.failed || _attempted.contains(item.localId)) continue;
      return item;
    }
    return null;
  }

  Future<void> _uploadOne(_PendingUpload item) async {
    final file = File('${_dir!.path}/${item.fileName}');
    try {
      final remote = await _api.upload(
        activityId: item.activityId,
        file: file,
        capturedAt: item.capturedAt,
        kind: item.kind,
        sourceAssetId: item.sourceId,
        onProgress: (sent, total) => _noteProgress(item.localId, sent, total),
      );
      if (item.cancelled) {
        final serverId = remote.serverId;
        if (serverId != null) {
          await _api.delete(activityId: item.activityId, mediaId: serverId);
        }
        if (file.existsSync()) await file.delete();
        return;
      }
      _pending.remove(item);
      _progress.remove(item.localId);
      if (item.thumbName != null && remote.serverId != null) {
        _thumbs[remote.serverId!] = item.thumbName!;
      }
      final list = _visible.putIfAbsent(item.activityId, () => []);
      RideMediaRecord? previous;
      for (final row in list) {
        if (row.localId != item.localId) continue;
        previous = row;
        break;
      }
      final shown = _withStoredThumb(
        remote,
      ).copyWith(sortOrder: previous?.sortOrder ?? item.sortOrder);
      list.removeWhere((row) => row.localId == item.localId);
      list.add(shown);
      list.sort(compareRideMedia);
      await _persist();
      if (file.existsSync()) await file.delete();
      notifyListeners();
      _dropCoverCache(item.activityId);
      await _pushOrder(item.activityId);
    } catch (_) {
      if (item.cancelled) return;
      item.failed = true;
      _progress.remove(item.localId);
      _replacePending(item);
      await _persist();
      notifyListeners();
    }
  }

  void _replacePending(_PendingUpload item) {
    final list = _visible[item.activityId];
    if (list == null) return;
    final index = list.indexWhere((row) => row.localId == item.localId);
    if (index < 0) return;
    list[index] = _recordFor(item);
  }

  void _noteProgress(String localId, int sent, int total) {
    if (total <= 0) return;
    _progress[localId] = sent / total;
    final now = DateTime.now();
    final last = _progressTick;
    if (sent < total &&
        last != null &&
        now.difference(last) < const Duration(milliseconds: 200)) {
      return;
    }
    _progressTick = now;
    notifyListeners();
  }

  List<_PendingUpload> _readPending() {
    final raw = _prefs?.getString(pendingKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final items = <_PendingUpload>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final pending = _PendingUpload.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (pending != null) items.add(pending);
      }
      return items;
    } catch (_) {
      return const [];
    }
  }

  Map<String, String> _readThumbs() {
    final raw = _prefs?.getString(thumbsKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.value is String) '${entry.key}': entry.value as String,
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setString(
      pendingKey,
      jsonEncode([for (final item in _pending) item.toJson()]),
    );
    await prefs.setString(thumbsKey, jsonEncode(_thumbs));
  }

  void _deleteFile(String? name) {
    if (name == null || name.isEmpty || _dir == null) return;
    final file = File('${_dir!.path}/$name');
    if (file.existsSync()) file.deleteSync();
  }

  static String? _optionalText(Object? value) {
    final text = '$value'.trim();
    if (text.isEmpty || text == 'null') return null;
    return text;
  }

  static int _sortOrder(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value'.trim()) ?? 0;
  }

  String _id() {
    final now = DateTime.now().microsecondsSinceEpoch;
    return '$now-${_random.nextInt(1 << 32)}';
  }

  static String _extension(String path, String kind) {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    if (dot > 0 && dot < name.length - 1) {
      return name.substring(dot).toLowerCase();
    }
    return kind == 'video' ? '.mp4' : '.jpg';
  }

  static bool _allowed(String ext) {
    const images = {'.jpg', '.jpeg', '.png', '.gif', '.webp', '.heic', '.heif'};
    const videos = {'.mp4', '.mov'};
    return images.contains(ext) || videos.contains(ext);
  }
}
