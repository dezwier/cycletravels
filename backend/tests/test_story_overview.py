import importlib.util
import sys
from datetime import datetime
from pathlib import Path
from uuid import UUID, uuid4

import pytest

_BACKEND = Path(__file__).resolve().parents[1]


def _load(name: str, relative: str):
    spec = importlib.util.spec_from_file_location(name, _BACKEND / relative)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


activity_list = _load(
    "activity_list_overview_under_test",
    "app/services/activity_list.py",
)
story_select = _load(
    "story_select_overview_under_test",
    "app/services/story_select.py",
)

preview_polylines = activity_list.preview_polylines
encode_story_cursor = story_select.encode_story_cursor
decode_story_cursor = story_select.decode_story_cursor
ranked_story_ids = story_select.ranked_story_ids
story_comes_after_cursor = story_select.story_comes_after_cursor
story_list_sort_key = story_select.story_list_sort_key
story_preview_from_geometries = story_select.story_preview_from_geometries


def test_default_order_is_last_activity_recent_first():
    older = UUID(int=1)
    newer = UUID(int=2)
    undated = UUID(int=3)
    rows = [
        (None, datetime(2026, 9, 1), older),
        (None, datetime(2026, 9, 18), newer),
        (None, None, undated),
    ]
    ordered = sorted(
        rows, key=lambda row: story_list_sort_key(row[0], row[1], row[2])
    )
    assert [row[2] for row in ordered] == [newer, older, undated]


def test_custom_sort_order_wins_over_last_activity():
    pinned = UUID(int=1)
    recent = UUID(int=2)
    rows = [
        (None, datetime(2026, 9, 20), recent),
        (0, datetime(2026, 1, 1), pinned),
    ]
    ordered = sorted(
        rows, key=lambda row: story_list_sort_key(row[0], row[1], row[2])
    )
    assert [row[2] for row in ordered] == [pinned, recent]


def test_reorder_assigns_sequential_ranks():
    first = uuid4()
    second = uuid4()
    third = uuid4()
    ranks = ranked_story_ids([third, first, second], {first, second, third})
    assert ranks == [(third, 0), (first, 1), (second, 2)]


def test_reorder_rejects_partial_or_duplicate_ids():
    first = uuid4()
    second = uuid4()
    with pytest.raises(ValueError, match="permutation"):
        ranked_story_ids([first], {first, second})
    with pytest.raises(ValueError, match="Duplicate"):
        ranked_story_ids([first, first], {first})


def test_cursor_walks_sorted_stories():
    ids = [UUID(int=i) for i in range(1, 5)]
    rows = [
        (None, datetime(2026, 9, 10), ids[0]),
        (None, datetime(2026, 9, 12), ids[1]),
        (None, datetime(2026, 9, 14), ids[2]),
        (None, datetime(2026, 9, 16), ids[3]),
    ]
    ordered = sorted(
        rows, key=lambda row: story_list_sort_key(row[0], row[1], row[2])
    )
    first = ordered[:2]
    cursor = encode_story_cursor(*first[-1])
    rest = [
        row
        for row in ordered
        if story_comes_after_cursor(row[0], row[1], row[2], cursor)
    ]
    assert [row[2] for row in first] == [ids[3], ids[2]]
    assert [row[2] for row in rest] == [ids[1], ids[0]]
    decoded = decode_story_cursor(cursor)
    assert decoded[2] == ids[2]


def test_preview_keeps_activities_as_separate_polylines():
    geometries = [
        {"type": "LineString", "coordinates": [[4.0, 51.0], [4.1, 51.1]]},
        {"type": "LineString", "coordinates": [[5.0, 50.0], [5.2, 50.2]]},
        {
            "type": "MultiLineString",
            "coordinates": [
                [[1.0, 1.0], [1.1, 1.1]],
                [[2.0, 2.0], [2.1, 2.1]],
            ],
        },
    ]
    preview = story_preview_from_geometries(
        geometries, preview_polylines=preview_polylines
    )
    assert len(preview) == 4
    assert preview[0][0] == [4.0, 51.0]
    assert preview[1][0] == [5.0, 50.0]
    assert preview[2][0] == [1.0, 1.0]
    assert preview[3][0] == [2.0, 2.0]
