from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

from app.schemas.track_detail import TrackDetail
from app.services.gpx_parse import TrackPoint
from app.services.track_detail import _payload, activity_detail, route_detail


def test_payload_exposes_id_for_track_detail():
    route_id = uuid4()
    detail = _payload(
        kind="route",
        id=route_id,
        name="Canal",
        distance_m=3200,
        duration_s=900,
        elevation_m=40,
        elevation_loss_m=12,
        coordinates=[[4.0, 51.0], [4.1, 51.1]],
        waypoints=[[4.0, 51.0], [4.1, 51.1]],
        elevation_profile=[],
        hr_profile=[],
        power_profile=[],
        surface_mix=[],
        builder_prefs=None,
        min_lat=51.0,
        max_lat=51.1,
        min_lng=4.0,
        max_lng=4.1,
    )
    parsed = TrackDetail(**detail)
    assert parsed.id == route_id
    assert parsed.kind == "route"
    assert parsed.name == "Canal"
    assert "row_id" not in detail


def _ride_row(**overrides):
    data = {
        "id": uuid4(),
        "name": "Canal",
        "distance_m": 1000.0,
        "duration_s": 300,
        "elapsed_s": 300,
        "elevation_m": 20.0,
        "elevation_loss_m": 5.0,
        "geometry_simplified": {
            "type": "LineString",
            "coordinates": [[4.0, 51.0], [4.1, 51.1]],
        },
        "elevation_profile": [
            {"d_m": 0, "ele_m": 10, "surface": "paved"},
            {"d_m": 100, "ele_m": 12, "surface": "gravel"},
        ],
        "hr_profile": [],
        "power_profile": [],
        "speed_profile": [],
        "surface_profile": {
            "spans": [
                {"d_m": 0, "surface": "paved"},
                {"d_m": 100, "surface": "gravel"},
            ],
            "mix": [
                {"surface": "paved", "distance_m": 100, "fraction": 1.0},
            ],
        },
        "surface_mix": [
            {"surface": "paved", "distance_m": 50, "fraction": 0.5},
            {"surface": "gravel", "distance_m": 50, "fraction": 0.5},
        ],
        "gpx_storage_key": "gpx/x",
        "min_lat": 51.0,
        "max_lat": 51.1,
        "min_lng": 4.0,
        "max_lng": 4.1,
    }
    data.update(overrides)
    return SimpleNamespace(**data)


def _db(row):
    db = MagicMock()
    db.query.return_value.filter.return_value.one_or_none.return_value = row
    return db


def _fail(*_args, **_kwargs):
    raise AssertionError("external lookup should be skipped")


def test_activity_detail_skips_gpx_and_match_when_cached(monkeypatch):
    monkeypatch.setattr("app.services.track_detail._gpx_points", _fail)
    monkeypatch.setattr("app.services.track_detail.match_surface", _fail)
    row = _ride_row()
    db = _db(row)
    result = activity_detail(db, SimpleNamespace(id=uuid4()), row.id)
    assert result["elevation_profile"][0]["surface"] == "paved"
    assert result["surface_mix"][1]["surface"] == "gravel"
    assert result["hr_profile"] == []
    assert result["power_profile"] == []
    assert db.commit.called is False


def test_activity_detail_returns_cached_sensor_profiles(monkeypatch):
    monkeypatch.setattr("app.services.track_detail._gpx_points", _fail)
    monkeypatch.setattr("app.services.track_detail.match_surface", _fail)
    row = _ride_row(
        hr_profile=[{"d_m": 0, "bpm": 140}, {"d_m": 100, "bpm": 152}],
        power_profile=[{"d_m": 0, "w": 180}, {"d_m": 100, "w": 210}],
        speed_profile=[{"d_m": 0, "kmh": 28, "v": 2}, {"d_m": 100, "kmh": 32}],
    )
    db = _db(row)
    result = activity_detail(db, SimpleNamespace(id=uuid4()), row.id)
    assert result["hr_profile"][1]["bpm"] == 152
    assert result["power_profile"][1]["w"] == 210
    assert result["speed_profile"][1]["kmh"] == 32
    assert db.commit.called is False


def test_activity_detail_refreshes_stale_speed_profile(monkeypatch):
    fresh = [{"d_m": 0, "kmh": 28.0, "v": 2}, {"d_m": 100, "kmh": 32.0}]
    monkeypatch.setattr(
        "app.services.track_detail._gpx_points",
        lambda _key: [
            TrackPoint(lat=51.0, lng=4.0),
            TrackPoint(lat=51.1, lng=4.1),
        ],
    )
    monkeypatch.setattr(
        "app.services.track_detail.speed_profile_from_points",
        lambda _points: fresh,
    )
    monkeypatch.setattr("app.services.track_detail.match_surface", _fail)
    row = _ride_row(
        speed_profile=[{"d_m": 0, "kmh": 110}, {"d_m": 100, "kmh": 28}],
    )
    db = _db(row)
    result = activity_detail(db, SimpleNamespace(id=uuid4()), row.id)
    assert result["speed_profile"][0]["kmh"] == 28.0
    assert row.speed_profile[0]["kmh"] == 28.0
    assert db.commit.called


def test_activity_detail_persists_profile_and_surface(monkeypatch):
    points = [
        TrackPoint(lat=51.0, lng=4.0, ele=10),
        TrackPoint(lat=51.1, lng=4.1, ele=14),
    ]
    matched = {
        "mix": [{"surface": "paved", "distance_m": 100.0, "fraction": 1.0}],
        "spans": [{"d_m": 0, "surface": "paved"}],
    }
    monkeypatch.setattr("app.services.track_detail._gpx_points", lambda _key: points)
    monkeypatch.setattr("app.services.track_detail.match_surface", lambda *_a, **_k: matched)
    row = _ride_row(
        elevation_profile=None,
        elevation_loss_m=None,
        surface_profile=None,
        surface_mix=None,
    )
    db = _db(row)
    result = activity_detail(db, SimpleNamespace(id=uuid4()), row.id)
    assert result["elevation_profile"]
    assert result["elevation_profile"][0]["surface"] == "paved"
    assert row.elevation_profile == result["elevation_profile"]
    assert row.surface_profile == matched
    assert row.surface_mix
    assert row.elevation_loss_m is not None
    assert db.commit.called


def test_route_detail_skips_gpx_and_match_when_cached(monkeypatch):
    monkeypatch.setattr("app.services.track_detail._gpx_points", _fail)
    monkeypatch.setattr("app.services.track_detail.match_surface", _fail)
    row = _ride_row()
    row.title = "Canal"
    row.elevation_gain_m = 20.0
    row.elevation = 20.0
    row.length = 1.0
    row.waypoints = [[4.0, 51.0], [4.1, 51.1]]
    row.builder_prefs = None
    monkeypatch.setattr(
        "app.services.track_detail.owned_gpx_route",
        lambda _db, _pid, _rid: row,
    )
    db = MagicMock()
    result = route_detail(db, SimpleNamespace(id=uuid4()), row.id)
    assert result["kind"] == "route"
    assert result["elevation_profile"][1]["surface"] == "gravel"
    assert db.commit.called is False
