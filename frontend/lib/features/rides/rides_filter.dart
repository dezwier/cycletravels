import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ActivityStoryFacet {
  const ActivityStoryFacet({required this.id, required this.title});

  final String id;
  final String title;
}

class ActivityFacets {
  const ActivityFacets({
    this.minStartedAt,
    this.maxStartedAt,
    this.minDistanceM,
    this.maxDistanceM,
    this.minDurationS,
    this.maxDurationS,
    this.sportTypes = const [],
    this.stories = const [],
  });

  final DateTime? minStartedAt;
  final DateTime? maxStartedAt;
  final double? minDistanceM;
  final double? maxDistanceM;
  final int? minDurationS;
  final int? maxDurationS;
  final List<String> sportTypes;
  final List<ActivityStoryFacet> stories;

  factory ActivityFacets.fromJson(Map<String, dynamic> json) {
    return ActivityFacets(
      minStartedAt: _asDate(json['min_started_at']),
      maxStartedAt: _asDate(json['max_started_at']),
      minDistanceM: _asDouble(json['min_distance_m']),
      maxDistanceM: _asDouble(json['max_distance_m']),
      minDurationS: _asInt(json['min_duration_s']),
      maxDurationS: _asInt(json['max_duration_s']),
      sportTypes: (json['sport_types'] as List? ?? [])
          .map((e) => '$e'.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      stories: _asStories(json['stories']),
    );
  }

  static List<ActivityStoryFacet> _asStories(Object? raw) {
    if (raw is! List) return const [];
    final stories = <ActivityStoryFacet>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final id = '${item['id'] ?? ''}'.trim();
      final title = '${item['title'] ?? ''}'.trim();
      if (id.isEmpty || title.isEmpty) continue;
      stories.add(ActivityStoryFacet(id: id, title: title));
    }
    return stories;
  }

  static DateTime? _asDate(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse('$value');
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse('$value');
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value');
  }
}

class RidesFilter {
  const RidesFilter({
    this.name = '',
    this.startedAfter,
    this.startedBefore,
    this.minDistanceM,
    this.maxDistanceM,
    this.minDurationS,
    this.maxDurationS,
    this.sportTypes = const {},
    this.storyIds = const {},
  });

  static const storageKey = 'rides_filter_v1';

  final String name;
  final DateTime? startedAfter;
  final DateTime? startedBefore;
  final double? minDistanceM;
  final double? maxDistanceM;
  final int? minDurationS;
  final int? maxDurationS;
  final Set<String> sportTypes;
  final Set<String> storyIds;

  bool get hasActiveFilters =>
      name.trim().isNotEmpty ||
      startedAfter != null ||
      startedBefore != null ||
      minDistanceM != null ||
      maxDistanceM != null ||
      minDurationS != null ||
      maxDurationS != null ||
      sportTypes.isNotEmpty ||
      storyIds.isNotEmpty;

  @override
  bool operator ==(Object other) {
    return other is RidesFilter &&
        other.name == name &&
        other.startedAfter == startedAfter &&
        other.startedBefore == startedBefore &&
        other.minDistanceM == minDistanceM &&
        other.maxDistanceM == maxDistanceM &&
        other.minDurationS == minDurationS &&
        other.maxDurationS == maxDurationS &&
        other.sportTypes.length == sportTypes.length &&
        other.sportTypes.containsAll(sportTypes) &&
        other.storyIds.length == storyIds.length &&
        other.storyIds.containsAll(storyIds);
  }

  @override
  int get hashCode => Object.hash(
    name,
    startedAfter,
    startedBefore,
    minDistanceM,
    maxDistanceM,
    minDurationS,
    maxDurationS,
    Object.hashAllUnordered(sportTypes),
    Object.hashAllUnordered(storyIds),
  );

  RidesFilter copyWith({
    String? name,
    DateTime? startedAfter,
    DateTime? startedBefore,
    double? minDistanceM,
    double? maxDistanceM,
    int? minDurationS,
    int? maxDurationS,
    Set<String>? sportTypes,
    Set<String>? storyIds,
    bool clearStartedAfter = false,
    bool clearStartedBefore = false,
    bool clearMinDistance = false,
    bool clearMaxDistance = false,
    bool clearMinDuration = false,
    bool clearMaxDuration = false,
  }) {
    return RidesFilter(
      name: name ?? this.name,
      startedAfter: clearStartedAfter
          ? null
          : (startedAfter ?? this.startedAfter),
      startedBefore: clearStartedBefore
          ? null
          : (startedBefore ?? this.startedBefore),
      minDistanceM: clearMinDistance
          ? null
          : (minDistanceM ?? this.minDistanceM),
      maxDistanceM: clearMaxDistance
          ? null
          : (maxDistanceM ?? this.maxDistanceM),
      minDurationS: clearMinDuration
          ? null
          : (minDurationS ?? this.minDurationS),
      maxDurationS: clearMaxDuration
          ? null
          : (maxDurationS ?? this.maxDurationS),
      sportTypes: sportTypes ?? this.sportTypes,
      storyIds: storyIds ?? this.storyIds,
    );
  }

  Map<String, dynamic> toQueryParameters() {
    return {
      if (name.trim().isNotEmpty) 'name': name.trim(),
      if (startedAfter != null)
        'started_after': startedAfter!.toUtc().toIso8601String(),
      if (startedBefore != null)
        'started_before': startedBefore!.toUtc().toIso8601String(),
      if (minDistanceM != null) 'min_distance_m': '${minDistanceM!}',
      if (maxDistanceM != null) 'max_distance_m': '${maxDistanceM!}',
      if (minDurationS != null) 'min_duration_s': '$minDurationS',
      if (maxDurationS != null) 'max_duration_s': '$maxDurationS',
      if (sportTypes.isNotEmpty) 'sport_type': sportTypes.toList(),
      if (storyIds.isNotEmpty) 'story_id': storyIds.toList(),
    };
  }

  Map<String, dynamic> toAssignFilters() {
    return {
      if (name.trim().isNotEmpty) 'name': name.trim(),
      if (startedAfter != null)
        'started_after': startedAfter!.toUtc().toIso8601String(),
      if (startedBefore != null)
        'started_before': startedBefore!.toUtc().toIso8601String(),
      if (minDistanceM != null) 'min_distance_m': minDistanceM,
      if (maxDistanceM != null) 'max_distance_m': maxDistanceM,
      if (minDurationS != null) 'min_duration_s': minDurationS,
      if (maxDurationS != null) 'max_duration_s': maxDurationS,
      if (sportTypes.isNotEmpty) 'sport_type': sportTypes.toList(),
      if (storyIds.isNotEmpty) 'story_id': storyIds.toList(),
    };
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'started_after': startedAfter?.toUtc().toIso8601String(),
      'started_before': startedBefore?.toUtc().toIso8601String(),
      'min_distance_m': minDistanceM,
      'max_distance_m': maxDistanceM,
      'min_duration_s': minDurationS,
      'max_duration_s': maxDurationS,
      'sport_types': sportTypes.toList(),
      'story_ids': storyIds.toList(),
    };
  }

  factory RidesFilter.fromJson(Map<String, dynamic> json) {
    final sports = json['sport_types'];
    final stories = json['story_ids'];
    return RidesFilter(
      name: '${json['name'] ?? ''}',
      startedAfter: ActivityFacets._asDate(json['started_after']),
      startedBefore: ActivityFacets._asDate(json['started_before']),
      minDistanceM: ActivityFacets._asDouble(json['min_distance_m']),
      maxDistanceM: ActivityFacets._asDouble(json['max_distance_m']),
      minDurationS: ActivityFacets._asInt(json['min_duration_s']),
      maxDurationS: ActivityFacets._asInt(json['max_duration_s']),
      sportTypes: {
        if (sports is List)
          for (final item in sports)
            if ('$item'.trim().isNotEmpty) '$item'.trim(),
      },
      storyIds: {
        if (stories is List)
          for (final item in stories)
            if ('$item'.trim().isNotEmpty) '$item'.trim(),
      },
    );
  }

  static Future<RidesFilter> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return const RidesFilter();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return RidesFilter.fromJson(decoded);
      if (decoded is Map) {
        return RidesFilter.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return const RidesFilter();
  }

  Future<void> persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(toJson()));
    } catch (_) {}
  }
}
