from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

from app.services.route_gpx import (
    import_uploaded_route,
    route_gpx_key,
    route_to_list_item,
    save_planned_route,
)


def test_save_planned_route_stores_gpx(monkeypatch):
    stored = {}

    class FakeStorage:
        def put(self, key, data):
            stored["key"] = key
            stored["data"] = data
            return key

    monkeypatch.setattr("app.services.route_gpx.get_gpx_storage", lambda: FakeStorage())
    db = MagicMock()
    profile = SimpleNamespace(id=uuid4())
    route = save_planned_route(
        db,
        profile,
        title="Canal loop",
        coordinates=[[4.0, 51.0], [4.1, 51.1]],
        elevations=[10.0, 14.0],
        distance_m=1500,
        duration_s=420,
        elevation_m=4,
        elevation_loss_m=1,
    )
    assert route.title == "Canal loop"
    assert route.distance_m == 1500
    assert route.duration_s == 420
    assert route.elevation_gain_m == 4
    assert route.gpx_storage_key == route_gpx_key(profile.id, route.id)
    assert stored["key"] == route.gpx_storage_key
    xml = stored["data"].decode("utf-8")
    assert "<gpx" in xml
    assert "51.0" in xml
    assert db.commit.called


def test_save_planned_route_stores_surface_profile(monkeypatch):
    class FakeStorage:
        def put(self, key, data):
            return key

    monkeypatch.setattr("app.services.route_gpx.get_gpx_storage", lambda: FakeStorage())
    db = MagicMock()
    profile = SimpleNamespace(id=uuid4())
    profile_samples = [
        {"d_m": 0, "ele_m": 10, "surface": "paved"},
        {"d_m": 100, "ele_m": 14, "surface": "paved"},
    ]
    mix = [{"surface": "paved", "distance_m": 100, "fraction": 1.0}]
    route = save_planned_route(
        db,
        profile,
        title="Canal loop",
        coordinates=[[4.0, 51.0], [4.1, 51.1]],
        elevations=[10.0, 14.0],
        distance_m=1500,
        elevation_profile=profile_samples,
        surface_mix=mix,
    )
    assert route.surface_profile is not None
    assert route.surface_profile["spans"][0]["surface"] == "paved"
    assert route.surface_mix == mix
    assert route.elevation_profile == profile_samples


def test_route_to_list_item_exposes_preview():
    row = SimpleNamespace(
        id=uuid4(),
        title="Ridge",
        time_updated=None,
        distance_m=3200,
        length=3.2,
        duration_s=900,
        elevation_gain_m=80,
        elevation=80,
        min_lat=51.0,
        max_lat=51.1,
        min_lng=4.0,
        max_lng=4.1,
        geometry_simplified={
            "type": "LineString",
            "coordinates": [[4.0, 51.0], [4.1, 51.1]],
        },
    )
    item = route_to_list_item(row)
    assert item["name"] == "Ridge"
    assert item["preview"][0] == [4.0, 51.0]
    assert item["elevation_m"] == 80
    assert item["provider"] == "route"


def test_import_uploaded_route_uses_gpx_name(monkeypatch):
    monkeypatch.setattr("app.services.route_gpx.get_gpx_storage", lambda: MagicMock())
    db = MagicMock()
    profile = SimpleNamespace(id=uuid4())
    gpx = b"""<?xml version="1.0"?>
    <gpx version="1.1">
      <trk><name>Canal loop</name><trkseg>
        <trkpt lat="51.0" lon="4.0"><ele>10</ele></trkpt>
        <trkpt lat="51.01" lon="4.01"><ele>14</ele></trkpt>
      </trkseg></trk>
    </gpx>"""
    route = import_uploaded_route(
        db,
        profile,
        gpx_bytes=gpx,
        filename="ignored.gpx",
    )
    assert route.title == "Canal loop"
    assert route.distance_m > 0
    assert route.gpx_storage_key
    assert db.commit.called
