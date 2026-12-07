import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:lfd_app_check/lfd_app_check.dart';
import 'base_api_service.dart';

class ImageApiService extends BaseApiService {
  /// Upload an image file and return the URL
  /// Returns the image URL that can be used in image_url fields
  Future<String> uploadImage(File imageFile) async {
    try {
      final url = '${BaseApiService.baseUrl}/images/upload';
      
      // Create multipart request
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers.addAll(appCheckHeaders());
      
      // Add the image file
      final fileStream = imageFile.openRead();
      final fileLength = await imageFile.length();
      final fileName = imageFile.path.split('/').last;
      final contentType = _getContentType(fileName);
      
      request.files.add(
        http.MultipartFile(
          'file',
          fileStream,
          fileLength,
          filename: fileName,
          contentType: contentType,
        ),
      );
      
      // Send request
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final imageUrl = data['url'] as String;
        
        // Convert relative URL to absolute URL if needed
        if (imageUrl.startsWith('/')) {
          // Extract base URL without /api/v1
          final baseUrlWithoutApi = BaseApiService.baseUrl.replaceAll('/api/v1', '');
          return '$baseUrlWithoutApi$imageUrl';
        }
        return imageUrl;
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to upload image');
        } catch (_) {
          throw Exception('Failed to upload image. Status: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  MediaType? _getContentType(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();
    switch (extension) {
      case 'jpg':
      case 'jpeg':
        return MediaType('image', 'jpeg');
      case 'png':
        return MediaType('image', 'png');
      case 'gif':
        return MediaType('image', 'gif');
      case 'webp':
        return MediaType('image', 'webp');
      default:
        return MediaType('image', 'jpeg');
    }
  }
}

