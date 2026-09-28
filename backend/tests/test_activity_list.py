import importlib.util
import sys
from datetime import datetime
from pathlib import Path
from types import SimpleNamespace
from uuid import UUID, uuid4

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
facets_from_rows = activity_list.facets_from_rows
map_rows = activity_list.map_rows
matches_filters = activity_list.matches_filters
paginate_rows = activity_list.paginate_rows
recency_sort = activity_list.recency_sort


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


def test_recency_order_and_page_walk():
    ids = [UUID(int=i) for i in range(1, 6)]
    rows = [
        _row(name="a", started_at=datetime(2026, 9, 10), row_id=ids[0]),
        _row(name="b", started_at=datetime(2026, 9, 12), row_id=ids[1]),
        _row(name="c", started_at=datetime(2026, 9, 14), row_id=ids[2]),
        _row(name="d", started_at=datetime(2026, 9, 16), row_id=ids[3]),
        _row(name="e", started_at=datetime(2026, 9, 18), row_id=ids[4]),
    ]
    first = paginate_rows(rows, ActivityListFilters(), limit=2)
    assert [item["name"] for item in first["items"]] == ["e", "d"]
    assert first["total"] == 5
    assert first["distance_m"] == 5 * 32000.0
    assert first["duration_s"] == 5 * 5400
    assert first["next_cursor"]

    second = paginate_rows(
        rows, ActivityListFilters(), limit=2, cursor=first["next_cursor"]
    )
    assert [item["name"] for item in second["items"]] == ["c", "b"]
    third = paginate_rows(
        rows, ActivityListFilters(), limit=2, cursor=second["next_cursor"]
    )
    assert [item["name"] for item in third["items"]] == ["a"]
    assert third["next_cursor"] is None

    seen = [item["id"] for page in (first, second, third) for item in page["items"]]
    assert len(seen) == len(set(seen)) == 5


def test_chronology_order_and_page_walk():
    ids = [UUID(int=i) for i in range(1, 6)]
    rows = [
        _row(name="a", started_at=datetime(2026, 9, 10), row_id=ids[0]),
        _row(name="b", started_at=datetime(2026, 9, 12), row_id=ids[1]),
        _row(name="c", started_at=datetime(2026, 9, 14), row_id=ids[2]),
        _row(name="d", started_at=datetime(2026, 9, 16), row_id=ids[3]),
        _row(name="e", started_at=datetime(2026, 9, 18), row_id=ids[4]),
    ]
    first = paginate_rows(rows, ActivityListFilters(), limit=2, ascending=True)
    assert [item["name"] for item in first["items"]] == ["a", "b"]
    assert first["total"] == 5
    assert first["next_cursor"]

    second = paginate_rows(
        rows,
        ActivityListFilters(),
        limit=2,
        cursor=first["next_cursor"],
        ascending=True,
    )
    assert [item["name"] for item in second["items"]] == ["c", "d"]
    third = paginate_rows(
        rows,
        ActivityListFilters(),
        limit=2,
        cursor=second["next_cursor"],
        ascending=True,
    )
    assert [item["name"] for item in third["items"]] == ["e"]
    assert third["next_cursor"] is None


def test_chronology_nulls_sort_last():
    dated = _row(name="dated", started_at=datetime(2026, 1, 1), row_id=UUID(int=1))
    undated = _row(name="undated", started_at=None, row_id=UUID(int=9))
    ordered = activity_list.chronology_sort([undated, dated])
    assert [row.name for row in ordered] == ["dated", "undated"]


def test_nulls_sort_last():
    dated = _row(name="dated", started_at=datetime(2026, 1, 1), row_id=UUID(int=1))
    undated = _row(name="undated", started_at=None, row_id=UUID(int=9))
    ordered = recency_sort([undated, dated])
    assert [row.name for row in ordered] == ["dated", "undated"]


def test_name_date_distance_duration_sport_filters():
    rows = [
        _row(
            name="Morning loop",
            started_at=datetime(2026, 3, 1),
            distance_m=10000,
            duration_s=1800,
            sport_type="Ride",
        ),
        _row(
            name="Hill repeat",
            started_at=datetime(2026, 6, 1),
            distance_m=50000,
            duration_s=9000,
            sport_type="MountainBikeRide",
        ),
        _row(
            name="Night ride",
            started_at=datetime(2026, 9, 1),
            distance_m=25000,
            duration_s=3600,
            sport_type="GravelRide",
        ),
        _row(
            name="Dup",
            started_at=datetime(2026, 9, 1),
            distance_m=25000,
            duration_s=3600,
            sport_type="Ride",
            duplicate_of_id=uuid4(),
        ),
    ]
    name = paginate_rows(rows, ActivityListFilters(name="hill"))
    assert name["total"] == 1
    assert name["items"][0]["name"] == "Hill repeat"

    dates = paginate_rows(
        rows,
        ActivityListFilters(
            started_after=datetime(2026, 5, 1),
            started_before=datetime(2026, 7, 1),
        ),
    )
    assert dates["total"] == 1
    assert dates["items"][0]["name"] == "Hill repeat"

    distance = paginate_rows(
        rows, ActivityListFilters(min_distance_m=20000, max_distance_m=40000)
    )
    assert distance["total"] == 1
    assert distance["items"][0]["name"] == "Night ride"

    duration = paginate_rows(
        rows, ActivityListFilters(min_duration_s=1000, max_duration_s=2000)
    )
    assert duration["total"] == 1
    assert duration["items"][0]["name"] == "Morning loop"

    sport = paginate_rows(rows, ActivityListFilters(sport_types=("MountainBikeRide",)))
    assert sport["total"] == 1
    assert sport["items"][0]["sport_type"] == "MountainBikeRide"


def test_combined_filters():
    rows = [
        _row(name="Easy Ride", distance_m=12000, sport_type="Ride", started_at=datetime(2026, 4, 1)),
        _row(name="Hard Ride", distance_m=80000, sport_type="Ride", started_at=datetime(2026, 4, 2)),
        _row(name="Hard MTB", distance_m=80000, sport_type="mtb", started_at=datetime(2026, 4, 3)),
    ]
    page = paginate_rows(
        rows,
        ActivityListFilters(name="hard", min_distance_m=50000, sport_types=("Ride",)),
    )
    assert page["total"] == 1
    assert page["items"][0]["name"] == "Hard Ride"


def test_duplicates_excluded_from_match_and_facets():
    canonical = _row(name="Keep", sport_type="Ride", distance_m=10000, duration_s=1000)
    duplicate = _row(
        name="Skip",
        sport_type="mtb",
        distance_m=99999,
        duration_s=99999,
        started_at=datetime(2030, 1, 1),
        duplicate_of_id=canonical.id,
    )
    assert matches_filters(duplicate, ActivityListFilters()) is False
    facets = facets_from_rows([canonical, duplicate])
    assert facets["sport_types"] == ["Ride"]
    assert facets["stories"] == []
    assert facets["max_distance_m"] == 10000
    assert facets["max_duration_s"] == 1000
    assert "2030" not in (facets["max_started_at"] or "")


def test_map_rows_use_same_filters_and_skip_geometryless():
    matching = _row(name="Hill climb", distance_m=12000)
    too_short = _row(name="Hill sprint", distance_m=2000)
    no_geometry = _row(name="Hill indoor", geometry_simplified=None)
    older = _row(
        name="Hill yesterday",
        created_at=datetime(2026, 9, 18, 8, 0),
    )
    filters = ActivityListFilters(name="hill", min_distance_m=10000)
    visible = map_rows(
        [matching, too_short, no_geometry, older],
        filters,
        after=datetime(2026, 9, 19, 7, 0),
    )
    assert [row.name for row in visible] == ["Hill climb"]


def test_list_item_includes_bbox():
    row = _row(min_lat=50.0, max_lat=51.0, min_lng=3.0, max_lng=4.0)
    item = paginate_rows([row], ActivityListFilters())["items"][0]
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
    item = paginate_rows([row], ActivityListFilters())["items"][0]
    assert item["preview"][0] == [4.0, 51.0]
    assert item["preview"][-1] == [4.1, 51.1]
    assert item["route_color"] == "#E53935"
    assert item["story_id"] == str(story_id)
    assert item["story_title"] == "Alps By Bike"
    assert item["media"] is None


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


def test_story_filter_and_facets():
    first = uuid4()
    second = uuid4()
    alps = _row(name="Alps", started_at=datetime(2026, 9, 19))
    alps.story_id = first
    alps.story = SimpleNamespace(id=first, title="Alps By Bike")
    coast = _row(name="Coast", started_at=datetime(2026, 9, 18))
    coast.story_id = second
    coast.story = SimpleNamespace(id=second, title="Coast Ride")
    loose = _row(name="Loose", started_at=datetime(2026, 9, 17))
    page = paginate_rows(
        [alps, coast, loose], ActivityListFilters(story_ids=(first,))
    )
    assert page["total"] == 1
    assert page["items"][0]["name"] == "Alps"
    facets = facets_from_rows([alps, coast, loose])
    assert [story["title"] for story in facets["stories"]] == [
        "Alps By Bike",
        "Coast Ride",
    ]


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
