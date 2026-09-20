import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/stories/story_title.dart';

void main() {
  test('storyTitleCase capitalizes each word without lowering the rest', () {
    expect(storyTitleCase('alps by bike'), 'Alps By Bike');
    expect(storyTitleCase('ALPS'), 'ALPS');
    expect(storyTitleCase(''), '');
    expect(storyTitleCase(' a ride'), ' A Ride');
  });
}
