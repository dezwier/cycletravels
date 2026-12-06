import importlib.util
import sys
from datetime import datetime
from pathlib import Path
from types import SimpleNamespace
from uuid import uuid4

import pytest

_SPEC = importlib.util.spec_from_file_location(
    "activity_list_under_test",
    Path(__file__).resolve().parents[1] / "app/services/activity_list.py",
)
activity_list = importlib.util.module_from_spec(_SPEC)
sys.modules["activity_list_under_test"] = activity_list
assert _SPEC.loader is not None
_SPEC.loader.exec_module(activity_list)

ActivityListFilters = activity_list.ActivityListFilters
decode_cursor = activity_list.decode_cursor
encode_cursor = activity_list.encode_cursor
activity_to_list_item = activity_list.activity_to_list_item


def _row(
    *,
    name="Canal ride",
    started_at=datetime(2026, 9, 19, 7, 30),
    distance_m=32000.0,
    duration_s=5400,
    sport_type="Ride",
    duplicate_of_id=None,
    row_id=None,
    provider="strava",
    elevation_m=120.0,
    min_lat=51.0,
    max_lat=51.1,
    min_lng=4.0,
    max_lng=4.1,
    geometry_simplified="LINESTRING(4 51, 4.1 51.1)",
    created_at=datetime(2026, 9, 19, 8, 0),
):
    return SimpleNamespace(
        id=row_id or uuid4(),
        name=name,
        provider=provider,
        sport_type=sport_type,
        started_at=started_at,
        distance_m=distance_m,
        duration_s=duration_s,
        elevation_m=elevation_m,
        duplicate_of_id=duplicate_of_id,
        geometry_simplified=geometry_simplified,
        created_at=created_at,
        min_lat=min_lat,
        max_lat=max_lat,
        min_lng=min_lng,
        max_lng=max_lng,
    )


def test_cursor_roundtrip():
    row_id = uuid4()
    started = datetime(2026, 9, 19, 7, 30)
    cursor = encode_cursor(started, row_id)
    decoded_started, decoded_id = decode_cursor(cursor)
    assert decoded_id == row_id
    assert decoded_started == started


def test_cursor_null_started_at():
    row_id = uuid4()
    cursor = encode_cursor(None, row_id)
    started, decoded_id = decode_cursor(cursor)
    assert started is None
    assert decoded_id == row_id


def test_invalid_cursor_raises():
    with pytest.raises(ValueError):
        decode_cursor("not-a-cursor")


def test_list_item_uses_first_cover_media():
    later = SimpleNamespace(
        id=uuid4(),
        kind="image",
        filename="later.jpg",
        captured_at=datetime(2026, 9, 19, 12, 0),
        created_at=datetime(2026, 9, 19, 12, 1),
        sort_order=0,
    )
    earlier = SimpleNamespace(
        id=uuid4(),
        kind="image",
        filename="earlier.jpg",
        captured_at=datetime(2026, 9, 19, 8, 0),
        created_at=datetime(2026, 9, 19, 8, 1),
        sort_order=0,
    )
    video = SimpleNamespace(
        id=uuid4(),
        kind="video",
        filename="clip.mp4",
        captured_at=datetime(2026, 9, 19, 7, 0),
        created_at=datetime(2026, 9, 19, 7, 1),
        sort_order=0,
    )
    assert activity_list.card_cover([later, earlier, video]).filename == "clip.mp4"
    later.sort_order = 0
    earlier.sort_order = 1
    video.sort_order = 2
    assert activity_list.card_cover([later, earlier, video]).filename == "later.jpg"
    assert activity_list.card_cover([video]).filename == "clip.mp4"
    row = _row()
    row.cover_media = earlier
    item = activity_list.activity_to_list_item(row)
    assert item["media"]["kind"] == "image"
    assert item["media"]["url"].endswith("/activities/media/files/earlier.jpg")


def test_preview_downsamples_long_lines():
    coords = [[float(i), float(i) / 10] for i in range(200)]
    preview = activity_list.preview_coordinates(
        {"type": "LineString", "coordinates": coords},
        max_points=36,
    )
    assert preview is not None
    assert len(preview) == 36
    assert preview[0] == [0.0, 0.0]
    assert preview[-1] == [199.0, 19.9]


def test_list_item_includes_bbox():
    row = _row(min_lat=50.0, max_lat=51.0, min_lng=3.0, max_lng=4.0)
    item = activity_to_list_item(row)
    assert item["min_lat"] == 50.0
    assert item["max_lng"] == 4.0
    assert "geometry" not in item
    assert item["story_id"] is None
    assert item["story_title"] is None
    assert item["preview"] is None
    assert item["route_color"] is None


def test_list_item_includes_preview_and_story_color():
    story_id = uuid4()
    row = _row(
        geometry_simplified={
            "type": "LineString",
            "coordinates": [[4.0, 51.0], [4.05, 51.02], [4.1, 51.1]],
        }
    )
    row.story_id = story_id
    row.story = SimpleNamespace(id=story_id, route_color="#E53935", title="Alps By Bike")
    item = activity_to_list_item(row)
    assert item["preview"][0] == [4.0, 51.0]
    assert item["preview"][-1] == [4.1, 51.1]
    assert item["route_color"] == "#E53935"
    assert item["story_id"] == str(story_id)
    assert item["story_title"] == "Alps By Bike"
    assert item["media"] is None
