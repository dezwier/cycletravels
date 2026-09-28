import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../features/rides/ride_media.dart';
import 'base_api_service.dart';

class ActivityMediaApi extends BaseApiService {
  Future<List<RideMediaRecord>> list(String activityId) async {
    try {
      final response = await http.get(
        Uri.parse('${BaseApiService.baseUrl}/activities/$activityId/media'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body is! List) return const [];
        return [
          for (final item in body)
            if (item is Map<String, dynamic>)
              rideMediaFromJson(activityId, item)
            else if (item is Map)
              rideMediaFromJson(activityId, Map<String, dynamic>.from(item)),
        ];
      }
      throw handleError(response, 'load ride media');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<RideMediaRecord> upload({
    required String activityId,
    required File file,
    required DateTime capturedAt,
    required String kind,
    String? sourceAssetId,
    void Function(int sent, int total)? onProgress,
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${BaseApiService.baseUrl}/activities/$activityId/media'),
      );
      request.headers.addAll(BaseApiService.authHeaders());
      request.fields['captured_at'] = capturedAt.toUtc().toIso8601String();
      final source = sourceAssetId?.trim() ?? '';
      if (source.isNotEmpty) request.fields['source_asset_id'] = source;
      final length = await file.length();
      final name = _uploadName(file.path.split('/').last, kind);
      request.files.add(
        http.MultipartFile(
          'file',
          _progressStream(file, length, onProgress),
          length,
          filename: name,
        ),
      );
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body is Map<String, dynamic>) {
          return rideMediaFromJson(activityId, body);
        }
        if (body is Map) {
          return rideMediaFromJson(activityId, Map<String, dynamic>.from(body));
        }
        throw Exception('Failed to upload media');
      }
      throw handleError(response, 'upload ride media');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<void> reorder({
    required String activityId,
    required List<String> ids,
  }) async {
    try {
      final response = await http.put(
        Uri.parse(
          '${BaseApiService.baseUrl}/activities/$activityId/media/order',
        ),
        headers: BaseApiService.jsonHeaders(),
        body: jsonEncode({'ids': ids}),
      );
      if (response.statusCode == 204 || response.statusCode == 200) return;
      throw handleError(response, 'save ride media order');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<void> delete({
    required String activityId,
    required String mediaId,
  }) async {
    try {
      final response = await http.delete(
        Uri.parse(
          '${BaseApiService.baseUrl}/activities/$activityId/media/$mediaId',
        ),
        headers: BaseApiService.authHeaders(),
      );
      if (response.statusCode == 204 || response.statusCode == 200) return;
      throw handleError(response, 'delete ride media');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }
}

RideMediaRecord rideMediaFromJson(
  String activityId,
  Map<String, dynamic> json,
) {
  return RideMediaRecord(
    activityId: activityId,
    serverId: '${json['id']}',
    kind: '${json['kind'] ?? 'image'}',
    capturedAt:
        rideMediaCapturedAt(json['captured_at']) ??
        DateTime.fromMillisecondsSinceEpoch(0),
    url: absoluteMediaUrl('${json['url'] ?? ''}'),
    sourceId: _sourceId(json['source_asset_id']),
    sortOrder: _sortOrder(json['sort_order']),
  );
}

/// Capture time from the API. Values without a timezone are UTC.
DateTime? rideMediaCapturedAt(Object? raw) {
  final text = '$raw'.trim();
  if (text.isEmpty || text == 'null') return null;
  final parsed = DateTime.tryParse(text);
  if (parsed == null) return null;
  if (parsed.isUtc) return parsed.toLocal();
  final zoned = RegExp(r'(?:Z|[+-]\d{2}:\d{2})$').hasMatch(text);
  if (zoned) return parsed.toLocal();
  return DateTime.utc(
    parsed.year,
    parsed.month,
    parsed.day,
    parsed.hour,
    parsed.minute,
    parsed.second,
    parsed.millisecond,
    parsed.microsecond,
  ).toLocal();
}

String? _sourceId(Object? value) {
  final text = '$value'.trim();
  if (text.isEmpty || text == 'null') return null;
  return text;
}

int _sortOrder(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value'.trim()) ?? 0;
}

String absoluteMediaUrl(String url) {
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  final host = BaseApiService.baseUrl.replaceAll('/api/v1', '');
  return '$host$url';
}

Stream<List<int>> _progressStream(
  File file,
  int length,
  void Function(int sent, int total)? onProgress,
) async* {
  var sent = 0;
  await for (final chunk in file.openRead()) {
    sent += chunk.length;
    onProgress?.call(sent, length);
    yield chunk;
  }
}

String _uploadName(String fileName, String kind) {
  if (fileName.contains('.')) return fileName;
  return kind == 'video' ? '$fileName.mp4' : '$fileName.jpg';
}
