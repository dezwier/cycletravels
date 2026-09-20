import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/map/ride_line_style.dart';
import 'package:cycle_travels/features/rides/ride_selection.dart';

void main() {
  test('select all uses the filtered total, not the loaded page', () {
    final selection = RideSelection();
    selection.toggle('a');
    selection.toggle('b');
    expect(selection.selectedCount(50), 2);

    selection.selectAll();
    expect(selection.selectedCount(50), 50);
    expect(selection.isSelected('unloaded-id'), isTrue);

    selection.toggle('a');
    expect(selection.isSelected('a'), isFalse);
    expect(selection.selectedCount(50), 49);
    expect(selection.isSelected('unloaded-id'), isTrue);
  });

  test('assign payload keeps filters when selecting all', () {
    final selection = RideSelection();
    selection.selectAll();
    selection.toggle('skip-me');
    final payload = selection.toAssignPayload(
      filters: {
        'name': 'alps',
        'sport_type': ['Ride'],
      },
    );
    expect(payload['select_all'], isTrue);
    expect(payload['exclude_ids'], ['skip-me']);
    expect(payload['filters']['name'], 'alps');
  });

  test('individual ids are sent when not selecting all', () {
    final selection = RideSelection();
    selection.toggle('one');
    selection.toggle('two');
    final payload = selection.toAssignPayload(filters: const {});
    expect(payload['select_all'], isFalse);
    expect(payload['activity_ids'], unorderedEquals(['one', 'two']));
  });

  test('route color expression falls back to sage green', () {
    expect(RideLineStyle.colorExpression(), [
      'coalesce',
      ['get', 'route_color'],
      '#5E8B73',
    ]);
  });
}
