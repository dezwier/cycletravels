from datetime import datetime, timezone
from types import SimpleNamespace
from uuid import uuid4

from app.services.activity_map import (
    activity_to_map_feature,
    feature_collection,
    isoformat_utc,
    naive_utc,
)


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


def test_feature_collection_includes_all_rows():
    rows = [_row(), _row(name="Hill repeat")]
    geo = feature_collection(rows)
    assert geo["type"] == "FeatureCollection"
    assert len(geo["features"]) == 2
    assert geo["features"][1]["properties"]["name"] == "Hill repeat"
