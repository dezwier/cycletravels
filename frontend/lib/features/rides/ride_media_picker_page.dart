import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:video_player/video_player.dart';

import '../../shared/widgets/pulse_placeholder.dart';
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
      widget.library ?? PhotoRideMediaLibrary();
  final Map<String, Future<Uint8List?>> _thumbs = {};
  List<RideLibraryAsset> _assets = const [];
  final Set<String> _selected = {};
  bool _loading = true;
  bool _denied = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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
    if (!mounted) return;
    setState(() {
      _assets = assets;
      _loading = false;
    });
  }

  Future<Uint8List?> _thumb(RideLibraryAsset asset) {
    return _thumbs.putIfAbsent(asset.id, () async {
      final bytes = await asset.loadThumbnail();
      asset.thumbnail = bytes;
      return bytes;
    });
  }

  Future<void> _confirm() async {
    if (_selected.isEmpty || _saving) return;
    setState(() => _saving = true);
    final drafts = <RideMediaDraft>[];
    for (final asset in _assets) {
      if (!_selected.contains(asset.id)) continue;
      final file = await asset.loadFile();
      if (file == null) continue;
      drafts.add(
        RideMediaDraft(
          source: file,
          kind: asset.isVideo ? 'video' : 'image',
          capturedAt: asset.capturedAt,
          thumbnail: asset.thumbnail,
        ),
      );
    }
    if (drafts.isEmpty) {
      if (mounted) setState(() => _saving = false);
      return;
    }
    await (widget.store ?? RideMediaStore.instance).enqueue(
      widget.activityId,
      drafts,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final format = DateFormat('d MMM y, HH:mm');
    final range =
        '${format.format(widget.window.start)} – ${format.format(widget.window.end)}';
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
                    : Text(
                        _selected.isEmpty ? 'Add' : 'Add ${_selected.length}',
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        itemCount: 3,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, _) => const AspectRatio(
          aspectRatio: 3 / 4,
          child: PulsePlaceholder.image(),
        ),
      );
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
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No pictures or videos from this ride.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      itemCount: _assets.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => _tile(_assets[index]),
    );
  }

  Widget _tile(RideLibraryAsset asset) {
    final selected = _selected.contains(asset.id);
    return GestureDetector(
      onTap: () {
        setState(() {
          if (!_selected.add(asset.id)) _selected.remove(asset.id);
        });
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: AspectRatio(
          aspectRatio: asset.aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Colors.black),
              FutureBuilder<Uint8List?>(
                future: _thumb(asset),
                builder: (context, snapshot) {
                  final bytes = snapshot.data;
                  if (asset.isVideo) {
                    return _LibraryVideoPreview(asset: asset, poster: bytes);
                  }
                  if (bytes == null) return const PulsePlaceholder.image();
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
              if (selected)
                const Positioned(
                  top: 8,
                  right: 8,
                  child: Icon(
                    Icons.check_circle,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
            ],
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

/// Muted looping playback of one library video, at the file's own size.
class _LibraryVideoPreview extends StatefulWidget {
  const _LibraryVideoPreview({required this.asset, required this.poster});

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
