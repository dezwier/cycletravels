import importlib.util
import sys
from datetime import datetime, timezone
from pathlib import Path
from types import SimpleNamespace
from uuid import uuid4

_SPEC = importlib.util.spec_from_file_location(
    "activity_map_under_test",
    Path(__file__).resolve().parents[1] / "app/services/activity_map.py",
)
activity_map = importlib.util.module_from_spec(_SPEC)
sys.modules["activity_map_under_test"] = activity_map
assert _SPEC.loader is not None
_SPEC.loader.exec_module(activity_map)

activity_to_map_feature = activity_map.activity_to_map_feature
feature_collection = activity_map.feature_collection
isoformat_utc = activity_map.isoformat_utc
naive_utc = activity_map.naive_utc


def _row(**overrides):
    values = dict(
        id=uuid4(),
        name="Canal ride",
        provider="strava",
        sport_type="Ride",
        started_at=datetime(2026, 9, 19, 7, 30),
        created_at=datetime(2026, 9, 19, 12, 0, 0),
        distance_m=32000.0,
        duration_s=5400,
        elevation_m=120.0,
        geometry_simplified={
            "type": "LineString",
            "coordinates": [[4.0, 51.0], [4.1, 51.1]],
        },
    )
    values.update(overrides)
    return SimpleNamespace(**values)


def test_naive_utc_strips_offset():
    aware = datetime(2026, 9, 19, 12, 0, tzinfo=timezone.utc)
    assert naive_utc(aware) == datetime(2026, 9, 19, 12, 0)
    assert naive_utc(datetime(2026, 9, 19, 12, 0)) == datetime(2026, 9, 19, 12, 0)


def test_after_cutoff_is_exclusive():
    created = datetime(2026, 9, 19, 12, 0, 0)
    after = datetime(2026, 9, 19, 12, 0, 0, tzinfo=timezone.utc)
    assert not (naive_utc(created) > naive_utc(after))
    later = datetime(2026, 9, 19, 12, 0, 1)
    assert naive_utc(later) > naive_utc(after)


def test_map_feature_keeps_full_geometry_and_created_at():
    row = _row()
    feature = activity_to_map_feature(row)
    assert feature["type"] == "Feature"
    assert feature["id"] == str(row.id)
    assert feature["geometry"]["coordinates"] == [[4.0, 51.0], [4.1, 51.1]]
    assert feature["properties"]["distance_m"] == 32000.0
    assert feature["properties"]["created_at"] == isoformat_utc(row.created_at)
    assert feature["properties"]["created_at"].endswith("Z")
    assert "route_color" not in feature["properties"]
    assert "story_id" not in feature["properties"]


def test_map_feature_includes_story_color_when_assigned():
    story_id = uuid4()
    row = _row(story_id=story_id)
    row.story = SimpleNamespace(id=story_id, route_color="#C45C26", title="Alps By Bike")
    feature = activity_to_map_feature(row)
    assert feature["properties"]["story_id"] == str(story_id)
    assert feature["properties"]["route_color"] == "#C45C26"
    assert feature["properties"]["story_title"] == "Alps By Bike"


def test_feature_collection_includes_all_rows():
    rows = [_row(), _row(name="Hill repeat")]
    geo = feature_collection(rows)
    assert geo["type"] == "FeatureCollection"
    assert len(geo["features"]) == 2
    assert geo["features"][1]["properties"]["name"] == "Hill repeat"


def test_map_feature_includes_cover_media():
    row = _row()
    cover = SimpleNamespace(kind="image", url="/api/v1/activities/media/files/canal.jpg")
    feature = activity_to_map_feature(row, cover=cover)
    assert feature["properties"]["media_kind"] == "image"
    assert feature["properties"]["media_url"].endswith("/activities/media/files/canal.jpg")
    geo = feature_collection([row], covers={row.id: cover})
    assert geo["features"][0]["properties"]["media_kind"] == "image"
