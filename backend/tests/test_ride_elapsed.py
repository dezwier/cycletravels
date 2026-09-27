import os

os.environ.setdefault(
    "SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test"
)

from datetime import datetime, timedelta
from types import SimpleNamespace

from app.services.gpx_parse import TrackPoint, build_parsed_track, wall_clock_seconds
from app.services.providers.strava import StravaProvider
from app.services.track_detail import _remember_elapsed


def test_track_span_includes_a_pause():
    start = datetime(2024, 6, 1, 8)
    points = [
        TrackPoint(lat=51.0, lng=4.0, time=start),
        TrackPoint(lat=51.01, lng=4.01, time=start + timedelta(minutes=30)),
        TrackPoint(lat=51.02, lng=4.02, time=start + timedelta(minutes=90)),
    ]
    parsed = build_parsed_track(points, name="Ride")
    assert parsed.elapsed_s == 5400
    assert wall_clock_seconds(3600, parsed.elapsed_s) == 5400


def test_strava_keeps_moving_time_and_total_time():
    listed = StravaProvider()._listed(
        {
            "id": 1,
            "name": "Morning",
            "sport_type": "Ride",
            "moving_time": 3600,
            "elapsed_time": 5400,
        }
    )
    assert listed.duration_s == 3600
    assert listed.elapsed_s == 5400


def test_missing_elapsed_is_filled_from_track_times(monkeypatch):
    start = datetime(2024, 6, 1, 8)
    points = [
        TrackPoint(lat=51.0, lng=4.0, time=start),
        TrackPoint(lat=51.02, lng=4.02, time=start + timedelta(minutes=90)),
    ]
    monkeypatch.setattr(
        "app.services.track_detail._gpx_points",
        lambda _key: points,
    )
    row = SimpleNamespace(elapsed_s=None, gpx_storage_key="ride.gpx")
    db = SimpleNamespace(commit=lambda: None)

    assert _remember_elapsed(db, row) == 5400
    assert row.elapsed_s == 5400
    assert _remember_elapsed(db, row) == 5400
