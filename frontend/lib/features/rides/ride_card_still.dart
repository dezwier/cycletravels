part of 'ride_list_tile.dart';

/// Paused frame from a ride video, used as the card cover.
class _VideoStill extends StatefulWidget {
  const _VideoStill({required this.activityId, this.url, this.filePath});

  final String activityId;
  final String? url;
  final String? filePath;

  @override
  State<_VideoStill> createState() => _VideoStillState();
}

class _VideoStillState extends State<_VideoStill> {
  final _boundary = GlobalKey();
  VideoPlayerController? _controller;
  Uint8List? _still;
  var _ready = false;
  var _token = 0;

  @override
  void initState() {
    super.initState();
    _still = _peek();
    if (_still == null) unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _VideoStill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activityId == widget.activityId &&
        oldWidget.url == widget.url &&
        oldWidget.filePath == widget.filePath) {
      return;
    }
    _still = _peek();
    _ready = false;
    if (_still != null) {
      final controller = _controller;
      _controller = null;
      controller?.dispose();
      return;
    }
    unawaited(_load());
  }

  String? get _cacheKey {
    final id = widget.activityId.trim();
    final source = widget.filePath ?? widget.url;
    if (id.isEmpty || source == null || source.isEmpty) return null;
    return rideStillCacheKey(id, source);
  }

  Uint8List? _peek() {
    final key = _cacheKey;
    if (key == null) return null;
    return AppCache.instance.peekPreview(key);
  }

  @override
  void dispose() {
    _token++;
    final controller = _controller;
    _controller = null;
    controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final token = ++_token;
    final key = _cacheKey;
    if (key != null) {
      final cached = await AppCache.instance.readPreview(key);
      if (!mounted || token != _token) return;
      if (cached != null) {
        setState(() => _still = cached);
        return;
      }
    }
    final previous = _controller;
    _controller = null;
    _ready = false;
    await previous?.dispose();
    if (!mounted || token != _token) return;
    final controller = _open();
    if (controller == null) return;
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.pause();
      final duration = controller.value.duration;
      if (duration > const Duration(milliseconds: 500)) {
        await controller.seekTo(const Duration(milliseconds: 400));
        await controller.pause();
      }
      if (!mounted || token != _token) {
        await _drop(controller);
        return;
      }
      setState(() => _ready = true);
      if (key != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || token != _token) return;
          unawaited(_storeFrame(token, key));
        });
      }
    } catch (_) {
      await _drop(controller);
      if (!mounted || token != _token) return;
      setState(() => _ready = false);
    }
  }

  Future<void> _storeFrame(int token, String key) async {
    final boundary = _boundary.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    try {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final bytes = data?.buffer.asUint8List();
      if (bytes == null || !await _frameHasPicture(bytes)) return;
      await AppCache.instance.writePreview(key, bytes);
      if (!mounted || token != _token) return;
      final controller = _controller;
      setState(() => _still = bytes);
      if (controller != null) {
        _controller = null;
        await controller.dispose();
      }
    } catch (_) {}
  }

  Future<void> _drop(VideoPlayerController controller) async {
    if (_controller != controller) return;
    _controller = null;
    await controller.dispose();
  }

  VideoPlayerController? _open() {
    final path = widget.filePath;
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      return VideoPlayerController.file(File(path));
    }
    final url = widget.url;
    if (url == null || url.isEmpty) return null;
    return VideoPlayerController.networkUrl(
      Uri.parse(absoluteMediaUrl(url)),
      httpHeaders: BaseApiService.authHeaders(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final still = _still;
    if (still != null) {
      return Image.memory(
        still,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    final controller = _controller;
    if (!_ready || controller == null || !controller.value.isInitialized) {
      return const PulsePlaceholder.image();
    }
    final size = controller.value.size;
    if (size.width <= 0 || size.height <= 0) {
      return const PulsePlaceholder.image();
    }
    return RepaintBoundary(
      key: _boundary,
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}

Future<bool> _frameHasPicture(Uint8List png) async {
  try {
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    final raw = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    frame.image.dispose();
    codec.dispose();
    if (raw == null) return false;
    final pixels = raw.lengthInBytes ~/ 4;
    if (pixels == 0) return false;
    final step = pixels < 48 ? 1 : pixels ~/ 48;
    var lit = 0;
    for (var i = 0; i < pixels; i += step) {
      final offset = i * 4;
      final lum =
          raw.getUint8(offset) +
          raw.getUint8(offset + 1) +
          raw.getUint8(offset + 2);
      if (lum > 48) lit++;
    }
    return lit >= 3;
  } catch (_) {
    return false;
  }
}
