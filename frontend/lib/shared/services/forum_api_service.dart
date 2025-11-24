import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_api_service.dart';

class ForumApiService extends BaseApiService {
  Future<List<Map<String, dynamic>>> getAllForums() async {
    try {
      final url = '${BaseApiService.baseUrl}/forums';
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => item as Map<String, dynamic>).toList();
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch forums');
        } catch (_) {
          throw Exception('Failed to fetch forums. Status: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> getForum(String forumId) async {
    try {
      final url = '${BaseApiService.baseUrl}/forums/$forumId';
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch forum');
        } catch (_) {
          throw Exception('Failed to fetch forum. Status: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> createTopicWithMessage({
    required String forumId,
    required String title,
    String? description,
    required String firstMessage,
    required String profileId,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/topics?profile_id=$profileId';
      
      final Map<String, dynamic> body = {
        'title': title,
        'forum_id': forumId,
        'first_message': firstMessage,
      };
      if (description != null && description.isNotEmpty) {
        body['description'] = description;
      }
      
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      
      if (response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw handleError(response, 'create topic');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<List<Map<String, dynamic>>> getMessagesByTopic(String topicId) async {
    try {
      final url = '${BaseApiService.baseUrl}/topics/$topicId/messages';
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => item as Map<String, dynamic>).toList();
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch messages');
        } catch (_) {
          throw Exception('Failed to fetch messages. Status: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<List<Map<String, dynamic>>> getTopicsByForum(String forumId) async {
    try {
      final url = '${BaseApiService.baseUrl}/forums/$forumId/topics';
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => item as Map<String, dynamic>).toList();
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch topics');
        } catch (_) {
          throw Exception('Failed to fetch topics. Status: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<List<Map<String, dynamic>>> getRecentTopics({int limit = 10}) async {
    try {
      final url = '${BaseApiService.baseUrl}/topics/recent?limit=$limit';
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => item as Map<String, dynamic>).toList();
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch recent topics');
        } catch (_) {
          throw Exception('Failed to fetch recent topics. Status: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> createMessage({
    required String topicId,
    required String message,
    required String profileId,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/topics/$topicId/messages?profile_id=$profileId';
      
      final Map<String, dynamic> body = {
        'message': message,
      };
      
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      
      if (response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw handleError(response, 'create message');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> updateMessage({
    required String topicId,
    required String messageId,
    required String message,
    required String profileId,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/topics/$topicId/messages/$messageId?profile_id=$profileId';
      
      final Map<String, dynamic> body = {
        'message': message,
      };
      
      final response = await http.put(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw handleError(response, 'update message');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<void> deleteMessage({
    required String topicId,
    required String messageId,
    required String profileId,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/topics/$topicId/messages/$messageId?profile_id=$profileId';
      
      final response = await http.delete(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode != 204) {
        throw handleError(response, 'delete message');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }
}

