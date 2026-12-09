import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/themes/app_theme.dart';
import 'ride_media.dart';
import 'ride_media_library.dart';
import 'ride_media_store.dart';
import 'ride_media_window.dart';

/// Grid of pictures and videos captured during one ride.
class RideMediaPickerPage extends StatefulWidget {
  const RideMediaPickerPage({
    super.key,
    required this.activityId,
    required this.window,
    this.library,
    this.store,
  });

  final String activityId;
  final RideMediaWindow window;
  final RideMediaLibrary? library;
  final RideMediaStore? store;

  @override
  State<RideMediaPickerPage> createState() => _RideMediaPickerPageState();
}

class _RideMediaPickerPageState extends State<RideMediaPickerPage> {
  late final RideMediaLibrary _library =
      widget.library ?? RideMediaLibrary.device();
  final Map<String, Future<Uint8List?>> _thumbs = {};
  List<RideLibraryAsset> _assets = const [];
  final Set<String> _selected = {};
  final List<String> _order = [];
  final Map<String, RideMediaRecord> _saved = {};
  String? _previewId;
  bool _loading = true;
  bool _denied = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_loading) setState(() => _loading = true);
    final access = await _library.requestAccess();
    if (!mounted) return;
    if (access != RideLibraryAccess.granted) {
      setState(() {
        _loading = false;
        _denied = true;
      });
      return;
    }
    final assets = await _library.inWindow(widget.window);
    final store = widget.store ?? RideMediaStore.instance;
    try {
      await store.refresh(widget.activityId);
    } catch (_) {}
    final records = store.forActivity(widget.activityId);
    final attached = attachedLibraryMedia(assets, records);
    if (!mounted) return;
    setState(() {
      _assets = assets;
      _saved
        ..clear()
        ..addAll(attached);
      _selected
        ..clear()
        ..addAll(attached.keys);
      _order
        ..clear()
        ..addAll(orderedLibraryIds(records, attached));
      if (_library.userPicked) {
        // The rider just chose these in the system picker.
        for (final asset in assets) {
          if (_selected.add(asset.id)) _order.add(asset.id);
        }
      }
      _loading = false;
    });
  }

  int get _freshCount {
    var count = 0;
    for (final asset in _assets) {
      if (_selected.contains(asset.id) && !_saved.containsKey(asset.id)) {
        count++;
      }
    }
    return count;
  }

  Future<void> _toggle(RideLibraryAsset asset) async {
    if (!_selected.contains(asset.id)) {
      setState(() {
        _selected.add(asset.id);
        if (!_order.contains(asset.id)) _order.add(asset.id);
        if (asset.isVideo) _previewId = asset.id;
      });
      return;
    }
    final saved = _saved[asset.id];
    final wasPreview = _previewId == asset.id;
    final orderIndex = _order.indexOf(asset.id);
    setState(() {
      _selected.remove(asset.id);
      _order.remove(asset.id);
      if (wasPreview) _previewId = null;
    });
    if (saved == null) return;
    try {
      await (widget.store ?? RideMediaStore.instance).remove(saved);
      _saved.remove(asset.id);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _selected.add(asset.id);
        if (!_order.contains(asset.id)) {
          if (orderIndex < 0 || orderIndex > _order.length) {
            _order.add(asset.id);
          } else {
            _order.insert(orderIndex, asset.id);
          }
        }
        if (wasPreview && asset.isVideo) _previewId = asset.id;
      });
    }
  }

  Future<Uint8List?> _thumb(RideLibraryAsset asset) {
    return _thumbs.putIfAbsent(asset.id, () async {
      final bytes = await asset.loadThumbnail();
      asset.thumbnail = bytes;
      return bytes;
    });
  }

  Future<void> _confirm() async {
    if (_saving) return;
    final byId = {for (final asset in _assets) asset.id: asset};
    final fresh = [
      for (final id in _order)
        if (_selected.contains(id) &&
            !_saved.containsKey(id) &&
            byId.containsKey(id))
          byId[id]!,
    ];
    if (fresh.isEmpty) {
      await _persistSelectedOrder();
      if (_selected.isNotEmpty && mounted) Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = true);
    final drafts = <RideMediaDraft>[];
    for (var index = 0; index < _order.length; index++) {
      final id = _order[index];
      if (!_selected.contains(id) || _saved.containsKey(id)) continue;
      final asset = byId[id];
      if (asset == null) continue;
      final file = await asset.loadFile();
      if (file == null) continue;
      drafts.add(
        RideMediaDraft(
          source: file,
          kind: asset.isVideo ? 'video' : 'image',
          capturedAt: asset.capturedAt,
          thumbnail: asset.thumbnail,
          sourceId: asset.id,
          sortOrder: index,
        ),
      );
    }
    if (drafts.isEmpty) {
      if (mounted) setState(() => _saving = false);
      return;
    }
    final store = widget.store ?? RideMediaStore.instance;
    await store.enqueue(widget.activityId, drafts);
    await _persistSelectedOrder();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _persistSelectedOrder() async {
    final store = widget.store ?? RideMediaStore.instance;
    final records = store.forActivity(widget.activityId);
    final bySource = {
      for (final record in records)
        if (record.sourceId != null && record.sourceId!.isNotEmpty)
          record.sourceId!: record,
    };
    final ids = <String>[];
    for (final assetId in _order) {
      if (!_selected.contains(assetId)) continue;
      final record = _saved[assetId] ?? bySource[assetId];
      if (record == null || record.id.isEmpty) continue;
      ids.add(record.id);
    }
    if (ids.isEmpty) return;
    await store.reorder(widget.activityId, ids);
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      final next = reorderRideMedia(_order, oldIndex, newIndex);
      _order
        ..clear()
        ..addAll(next);
    });
    unawaited(_persistSelectedOrder());
  }

  String _dayRange(RideMediaWindow window) {
    final day = DateFormat('d MMM y');
    final start = DateTime(
      window.start.year,
      window.start.month,
      window.start.day,
    );
    final end = DateTime(window.end.year, window.end.month, window.end.day);
    if (start == end) return day.format(start);
    return '${day.format(start)} – ${day.format(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final range = _dayRange(widget.window);
    return Scaffold(
      appBar: AppBar(title: const Text('Add media')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(range, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Expanded(child: _body()),
          if (_selected.isNotEmpty) _selectedStrip(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton(
                onPressed: _selected.isEmpty || _saving ? null : _confirm,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_freshCount == 0 ? 'Done' : 'Add $_freshCount'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return _mediaGrid([
        for (var i = 0; i < 12; i++)
          const AspectRatio(
            aspectRatio: 3 / 4,
            child: PulsePlaceholder.image(),
          ),
      ]);
    }
    if (_denied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Photo access is off. Enable it in Settings to add media from this ride.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _library.openSettings,
                child: const Text('Open Settings'),
              ),
            ],
          ),
        ),
      );
    }
    if (_assets.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _library.userPicked
                    ? 'No pictures or videos picked.'
                    : 'No pictures or videos from this ride.',
                textAlign: TextAlign.center,
              ),
              if (_library.userPicked) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _load,
                  child: const Text('Pick pictures or videos'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return _mediaGrid([for (final asset in _assets) _tile(asset)]);
  }

  Widget _mediaGrid(List<Widget> tiles) {
    const columns = 4;
    return ListView(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
      children: [
        for (var start = 0; start < tiles.length; start += columns)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var column = 0; column < columns; column++) ...[
                  if (column > 0) const SizedBox(width: 2),
                  Expanded(
                    child: start + column < tiles.length
                        ? tiles[start + column]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _selectedStrip() {
    final chosen = [
      for (final id in _order)
        if (_selected.contains(id)) _assetById(id),
    ].whereType<RideLibraryAsset>().toList();
    return SizedBox(
      height: 76,
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        itemCount: chosen.length,
        onReorder: _onReorder,
        proxyDecorator: (child, index, animation) {
          return Material(
            elevation: 6,
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: child,
          );
        },
        itemBuilder: (context, index) {
          final asset = chosen[index];
          return ReorderableDelayedDragStartListener(
            key: ValueKey(asset.id),
            index: index,
            child: Padding(
              padding: EdgeInsets.only(
                right: index == chosen.length - 1 ? 0 : 8,
              ),
              child: _SelectedThumb(
                asset: asset,
                preview: _thumb(asset),
                onRemove: () => _toggle(asset),
              ),
            ),
          );
        },
      ),
    );
  }

  RideLibraryAsset? _assetById(String id) {
    for (final asset in _assets) {
      if (asset.id == id) return asset;
    }
    return null;
  }

  Widget _tile(RideLibraryAsset asset) {
    final selected = _selected.contains(asset.id);
    return AspectRatio(
      aspectRatio: asset.aspectRatio,
      child: GestureDetector(
        onTap: () => _toggle(asset),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppTheme.darkGreen : Colors.transparent,
              width: 3,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Colors.black),
                FutureBuilder<Uint8List?>(
                  future: _thumb(asset),
                  builder: (context, snapshot) {
                    final bytes = snapshot.data;
                    if (asset.isVideo && selected && _previewId == asset.id) {
                      return _LibraryVideoPreview(
                        key: ValueKey(asset.id),
                        asset: asset,
                        poster: bytes,
                      );
                    }
                    if (bytes == null) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const PulsePlaceholder.image();
                      }
                      return _NoPreview(isVideo: asset.isVideo);
                    }
                    return Image.memory(bytes, fit: BoxFit.contain);
                  },
                ),
                if (asset.isVideo)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          _clock(asset.duration),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: _SelectMark(selected: selected),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _clock(Duration duration) {
    final seconds = duration.inSeconds;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remain = seconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = remain.toString().padLeft(2, '0');
    if (hours > 0) return '$hours:$mm:$ss';
    return '$minutes:$ss';
  }
}

/// Muted looping playback of the selected video.
class _LibraryVideoPreview extends StatefulWidget {
  const _LibraryVideoPreview({
    super.key,
    required this.asset,
    required this.poster,
  });

  final RideLibraryAsset asset;
  final Uint8List? poster;

  @override
  State<_LibraryVideoPreview> createState() => _LibraryVideoPreviewState();
}

class _LibraryVideoPreviewState extends State<_LibraryVideoPreview> {
  VideoPlayerController? _controller;
  var _token = 0;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final token = ++_token;
    final file = await widget.asset.loadFile();
    if (!mounted || token != _token || file == null) return;
    final controller = VideoPlayerController.file(file);
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted || token != _token) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.play();
    } catch (_) {
      return;
    }
    if (!mounted || token != _token) return;
    setState(() => _ready = true);
  }

  @override
  void dispose() {
    _token++;
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_ready && controller != null && controller.value.isInitialized) {
      final size = controller.value.size;
      return FittedBox(
        fit: BoxFit.contain,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(controller),
        ),
      );
    }
    final poster = widget.poster;
    if (poster != null) return Image.memory(poster, fit: BoxFit.contain);
    return const PulsePlaceholder.image();
  }
}

/// A picked video has no thumbnail: a dark tile with its icon.
class _NoPreview extends StatelessWidget {
  const _NoPreview({required this.isVideo});

  final bool isVideo;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Icon(
          isVideo ? Icons.play_circle_outline : Icons.image_outlined,
          color: Colors.white70,
          size: 32,
        ),
      ),
    );
  }
}

class _SelectMark extends StatelessWidget {
  const _SelectMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: selected ? AppTheme.darkGreen : Colors.black45,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: selected
          ? const Icon(Icons.check, color: Colors.white, size: 18)
          : null,
    );
  }
}

class _SelectedThumb extends StatelessWidget {
  const _SelectedThumb({
    required this.asset,
    required this.preview,
    required this.onRemove,
  });

  final RideLibraryAsset asset;
  final Future<Uint8List?> preview;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      height: 64,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: FutureBuilder<Uint8List?>(
                future: preview,
                builder: (context, snapshot) {
                  final bytes = snapshot.data;
                  if (bytes == null) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const PulsePlaceholder.image();
                    }
                    return _NoPreview(isVideo: asset.isVideo);
                  }
                  return Image.memory(bytes, fit: BoxFit.cover);
                },
              ),
            ),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: GestureDetector(
              onTap: onRemove,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black87,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.close, color: Colors.white, size: 16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ride media that came from these library items, keyed by library id.
Map<String, RideMediaRecord> attachedLibraryMedia(
  List<RideLibraryAsset> assets,
  List<RideMediaRecord> saved,
) {
  final used = <String>{};
  final attached = <String, RideMediaRecord>{};
  for (final asset in assets) {
    RideMediaRecord? match;
    for (final item in saved) {
      if (item.id.isEmpty || used.contains(item.id)) continue;
      if (_belongsToAsset(item, asset)) {
        match = item;
        break;
      }
    }
    if (match == null) continue;
    used.add(match.id);
    attached[asset.id] = match;
  }
  return attached;
}

List<String> orderedLibraryIds(
  List<RideMediaRecord> saved,
  Map<String, RideMediaRecord> attached,
) {
  final assetByRecord = {
    for (final entry in attached.entries) entry.value.id: entry.key,
  };
  return [
    for (final record in saved)
      if (assetByRecord[record.id] != null) assetByRecord[record.id]!,
  ];
}

bool _belongsToAsset(RideMediaRecord item, RideLibraryAsset asset) {
  final source = item.sourceId;
  if (source != null && source.isNotEmpty) return source == asset.id;
  final kind = asset.isVideo ? 'video' : 'image';
  if (item.kind != kind) return false;
  final gap = item.capturedAt.toUtc().difference(asset.capturedAt.toUtc());
  return gap.inSeconds.abs() <= 2;
}
