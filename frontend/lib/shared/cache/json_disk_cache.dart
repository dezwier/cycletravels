import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Gzipped JSON files under application support, keyed by slash-separated paths.
class JsonDiskCache {
  JsonDiskCache({
    Directory? root,
    Future<Directory> Function()? resolveRoot,
    Map<String, Map<String, dynamic>>? memory,
  }) : _root = root,
       _resolveRoot = resolveRoot,
       _memory = memory;

  /// In-memory store for widget tests (fake-async cannot complete dart:io).
  factory JsonDiskCache.memory([Map<String, Map<String, dynamic>>? store]) {
    return JsonDiskCache(memory: store ?? <String, Map<String, dynamic>>{});
  }

  final Directory? _root;
  final Future<Directory> Function()? _resolveRoot;
  final Map<String, Map<String, dynamic>>? _memory;
  Directory? _resolved;
  Future<void> _writes = Future<void>.value();

  Future<Directory> _base() async {
    if (_root != null) return _root;
    final resolved = _resolved;
    if (resolved != null) return resolved;
    final resolve = _resolveRoot ?? getApplicationSupportDirectory;
    final dir = Directory('${(await resolve()).path}/cycle_travels_cache');
    _resolved = dir;
    return dir;
  }

  Future<Map<String, dynamic>?> read(String key) async {
    final memory = _memory;
    if (memory != null) {
      final stored = memory[_memoryKey(key)];
      return stored == null ? null : _clone(stored);
    }
    try {
      final file = await _fileFor(key);
      if (!file.existsSync()) return null;
      final decoded = utf8.decode(gzip.decode(file.readAsBytesSync()));
      final json = jsonDecode(decoded);
      if (json is Map<String, dynamic>) return json;
      if (json is Map) return Map<String, dynamic>.from(json);
    } catch (_) {}
    return null;
  }

  Future<void> write(String key, Map<String, dynamic> value) {
    final memory = _memory;
    if (memory != null) {
      memory[_memoryKey(key)] = _clone(value);
      return Future<void>.value();
    }
    final pending = _writes.then((_) => _writeBody(key, value));
    _writes = pending.then((_) {}, onError: (_) {});
    return pending;
  }

  Future<void> _writeBody(String key, Map<String, dynamic> value) async {
    final file = await _fileFor(key);
    await file.parent.create(recursive: true);
    final bytes = gzip.encode(utf8.encode(jsonEncode(value)));
    await file.writeAsBytes(bytes);
  }

  Future<void> delete(String key) async {
    final memory = _memory;
    if (memory != null) {
      memory.remove(_memoryKey(key));
      return;
    }
    try {
      final file = await _fileFor(key);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  Future<void> deletePrefix(String prefix) async {
    final memory = _memory;
    if (memory != null) {
      final root = _memoryKey(prefix);
      memory.removeWhere((key, _) => key == root || key.startsWith('$root/'));
      return;
    }
    try {
      final base = await _base();
      final dir = Directory(_join(base.path, _segments(prefix)));
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    } catch (_) {}
  }

  Future<File> _fileFor(String key) async {
    final base = await _base();
    return File('${_join(base.path, _segments(key))}.json.gz');
  }

  static List<String> _segments(String key) {
    return [
      for (final part in key.split('/'))
        if (part.trim().isNotEmpty) _safeSegment(part),
    ];
  }

  static String _safeSegment(String part) {
    final trimmed = part.trim();
    if (trimmed.isEmpty) return '_';
    return trimmed.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  static String _join(String root, List<String> segments) {
    if (segments.isEmpty) return root;
    return '$root/${segments.join('/')}';
  }

  static String _memoryKey(String key) => _segments(key).join('/');

  static Map<String, dynamic> _clone(Map<String, dynamic> value) {
    return jsonDecode(jsonEncode(value)) as Map<String, dynamic>;
  }
}
