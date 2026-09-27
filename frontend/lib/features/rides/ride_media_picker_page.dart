import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
      return GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
        ),
        itemCount: 12,
        itemBuilder: (context, index) => const PulsePlaceholder.image(),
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
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
      ),
      itemCount: _assets.length,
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
      child: Stack(
        fit: StackFit.expand,
        children: [
          FutureBuilder<Uint8List?>(
            future: _thumb(asset),
            builder: (context, snapshot) {
              final bytes = snapshot.data;
              if (bytes == null) return const PulsePlaceholder.image();
              return Image.memory(bytes, fit: BoxFit.cover);
            },
          ),
          if (asset.isVideo)
            Positioned(
              left: 6,
              bottom: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Text(
                    _clock(asset.duration),
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),
            ),
          if (selected)
            const Positioned(
              top: 6,
              right: 6,
              child: Icon(Icons.check_circle, color: Colors.white),
            ),
        ],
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
