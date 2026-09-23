import 'dart:io';
import 'profile_api_service.dart';
import 'guide_api_service.dart';
import 'route_api_service.dart';
import 'story_api_service.dart';
import 'image_api_service.dart';
import 'forum_api_service.dart';

/// Main API service that acts as a facade for all domain-specific services
/// This maintains backward compatibility with existing code
class ApiService {
  final ProfileApiService _profileService = ProfileApiService();
  final GuideApiService _guideService = GuideApiService();
  final RouteApiService _routeService = RouteApiService();
  final StoryApiService _storyService = StoryApiService();
  final ImageApiService _imageService = ImageApiService();
  final ForumApiService _forumService = ForumApiService();

  // Profile methods
  Future<Map<String, dynamic>> createProfile({
    required String email,
    required String password,
  }) {
    return _profileService.createProfile(email: email, password: password);
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) {
    return _profileService.login(email: email, password: password);
  }

  Future<Map<String, dynamic>> getProfile(String profileId) {
    return _profileService.getProfile(profileId);
  }

  Future<Map<String, dynamic>> updateProfile({
    required String profileId,
    String? user,
    String? fullName,
    String? email,
    String? bio,
    String? imageUrl,
    String? location,
  }) {
    return _profileService.updateProfile(
      profileId: profileId,
      user: user,
      fullName: fullName,
      email: email,
      bio: bio,
      imageUrl: imageUrl,
      location: location,
    );
  }

  // Guide methods
  Future<Map<String, dynamic>> createGuide({
    required String title,
    String? summary,
    String? text,
    String? imageUrl,
    required String profileId,
  }) {
    return _guideService.createGuide(
      title: title,
      summary: summary,
      text: text,
      imageUrl: imageUrl,
      profileId: profileId,
    );
  }

  Future<List<Map<String, dynamic>>> getAllGuides() {
    return _guideService.getAllGuides();
  }

  Future<Map<String, dynamic>> getGuide(String guideId) {
    return _guideService.getGuide(guideId);
  }

  Future<Map<String, dynamic>> updateGuide({
    required String guideId,
    String? title,
    String? summary,
    String? text,
    String? imageUrl,
  }) {
    return _guideService.updateGuide(
      guideId: guideId,
      title: title,
      summary: summary,
      text: text,
      imageUrl: imageUrl,
    );
  }

  Future<void> deleteGuide(String guideId) {
    return _guideService.deleteGuide(guideId);
  }

  // Route methods
  Future<Map<String, dynamic>> createRoute({
    required String title,
    String? subtitle,
    String? summary,
    String? intro,
    String? text,
    String? country,
    double? length,
    double? elevation,
    String? difficulty,
    String? imageUrl,
    String? gpxUrl,
    double? latitude,
    double? longitude,
    String? category,
    required String profileId,
  }) {
    return _routeService.createRoute(
      title: title,
      subtitle: subtitle,
      summary: summary,
      intro: intro,
      text: text,
      country: country,
      length: length,
      elevation: elevation,
      difficulty: difficulty,
      imageUrl: imageUrl,
      gpxUrl: gpxUrl,
      latitude: latitude,
      longitude: longitude,
      category: category,
      profileId: profileId,
    );
  }

  Future<List<Map<String, dynamic>>> getAllRoutes() {
    return _routeService.getAllRoutes();
  }

  Future<Map<String, dynamic>> uploadRouteGpx(File file) {
    return _routeService.uploadGpx(file);
  }

  Future<Map<String, dynamic>> getRoute(String routeId) {
    return _routeService.getRoute(routeId);
  }

  Future<Map<String, dynamic>> updateRoute({
    required String routeId,
    String? title,
    String? subtitle,
    String? summary,
    String? intro,
    String? text,
    String? country,
    double? length,
    double? elevation,
    String? difficulty,
    String? imageUrl,
    String? gpxUrl,
    double? latitude,
    double? longitude,
    String? category,
  }) {
    return _routeService.updateRoute(
      routeId: routeId,
      title: title,
      subtitle: subtitle,
      summary: summary,
      intro: intro,
      text: text,
      country: country,
      length: length,
      elevation: elevation,
      difficulty: difficulty,
      imageUrl: imageUrl,
      gpxUrl: gpxUrl,
      latitude: latitude,
      longitude: longitude,
      category: category,
    );
  }

  Future<void> deleteRoute(String routeId) {
    return _routeService.deleteRoute(routeId);
  }

  // Story methods
  Future<Map<String, dynamic>> createStory({
    required String title,
    String? summary,
    String? text,
    required double latitude,
    required double longitude,
    String? imageUrl,
    required String profileId,
    String? routeId,
    String? routeColor,
    String kind = 'travel',
  }) {
    return _storyService.createStory(
      title: title,
      summary: summary,
      text: text,
      latitude: latitude,
      longitude: longitude,
      imageUrl: imageUrl,
      profileId: profileId,
      routeId: routeId,
      routeColor: routeColor,
      kind: kind,
    );
  }

  Future<Map<String, dynamic>> listStories({
    int limit = 20,
    String? cursor,
    String? profileId,
  }) {
    return _storyService.listStories(
      limit: limit,
      cursor: cursor,
      profileId: profileId,
    );
  }

  Future<List<Map<String, dynamic>>> getAllStories({String? profileId}) {
    return _storyService.getAllStories(profileId: profileId);
  }

  Future<Map<String, dynamic>> getStory(String storyId) {
    return _storyService.getStory(storyId);
  }

  Future<Map<String, dynamic>> updateStory({
    required String storyId,
    String? title,
    String? summary,
    String? text,
    double? latitude,
    double? longitude,
    String? imageUrl,
    String? routeId,
    String? routeColor,
  }) {
    return _storyService.updateStory(
      storyId: storyId,
      title: title,
      summary: summary,
      text: text,
      latitude: latitude,
      longitude: longitude,
      imageUrl: imageUrl,
      routeId: routeId,
      routeColor: routeColor,
    );
  }

  Future<void> deleteStory(String storyId) {
    return _storyService.deleteStory(storyId);
  }

  Future<void> reorderStories(List<String> ids) {
    return _storyService.reorderStories(ids);
  }

  Future<Map<String, dynamic>> assignActivities({
    required String storyId,
    required Map<String, dynamic> payload,
  }) {
    return _storyService.assignActivities(storyId: storyId, payload: payload);
  }

  Future<Map<String, dynamic>> assignRoutes({
    required String storyId,
    required Map<String, dynamic> payload,
  }) {
    return _storyService.assignRoutes(storyId: storyId, payload: payload);
  }

  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  }) {
    return _storyService.listStoryActivities(
      storyId: storyId,
      limit: limit,
      cursor: cursor,
    );
  }

  Future<Map<String, dynamic>> storyStats(String storyId) {
    return _storyService.storyStats(storyId);
  }

  Future<Map<String, dynamic>> storyMapGeoJson(String storyId) {
    return _storyService.storyMapGeoJson(storyId);
  }

  // Image methods
  Future<String> uploadImage(File imageFile) {
    return _imageService.uploadImage(imageFile);
  }

  // Forum methods
  Future<List<Map<String, dynamic>>> getAllForums() {
    return _forumService.getAllForums();
  }

  Future<Map<String, dynamic>> getForum(String forumId) {
    return _forumService.getForum(forumId);
  }

  Future<List<Map<String, dynamic>>> getTopicsByForum(String forumId) {
    return _forumService.getTopicsByForum(forumId);
  }

  Future<List<Map<String, dynamic>>> getMessagesByTopic(String topicId) {
    return _forumService.getMessagesByTopic(topicId);
  }

  Future<Map<String, dynamic>> createTopicWithMessage({
    required String forumId,
    required String title,
    String? description,
    required String firstMessage,
    required String profileId,
  }) {
    return _forumService.createTopicWithMessage(
      forumId: forumId,
      title: title,
      description: description,
      firstMessage: firstMessage,
      profileId: profileId,
    );
  }

  Future<List<Map<String, dynamic>>> getRecentTopics({int limit = 10}) {
    return _forumService.getRecentTopics(limit: limit);
  }

  Future<Map<String, dynamic>> createMessage({
    required String topicId,
    required String message,
    required String profileId,
  }) {
    return _forumService.createMessage(
      topicId: topicId,
      message: message,
      profileId: profileId,
    );
  }

  Future<Map<String, dynamic>> updateMessage({
    required String topicId,
    required String messageId,
    required String message,
    required String profileId,
  }) {
    return _forumService.updateMessage(
      topicId: topicId,
      messageId: messageId,
      message: message,
      profileId: profileId,
    );
  }

  Future<void> deleteMessage({
    required String topicId,
    required String messageId,
    required String profileId,
  }) {
    return _forumService.deleteMessage(
      topicId: topicId,
      messageId: messageId,
      profileId: profileId,
    );
  }
}
