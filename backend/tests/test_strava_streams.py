from datetime import datetime, timezone
from types import SimpleNamespace

from app.services.gpx_parse import parse_gpx_bytes
from app.services.providers.base import ListedActivity
from app.services.providers.strava import StravaProvider


def test_fetch_track_requests_heartrate_and_watts(monkeypatch):
    provider = StravaProvider()
    captured = {}

    def fake_get(_token, url, params=None):
        captured["url"] = url
        captured["params"] = params
        return SimpleNamespace(
            json=lambda: {
                "latlng": {"data": [[51.0, 4.0], [51.001, 4.001]]},
                "altitude": {"data": [10, 12]},
                "time": {"data": [0, 15]},
                "heartrate": {"data": [138, 146]},
                "watts": {"data": [190, 220]},
                "velocity_smooth": {"data": [5.0, 6.0]},
            }
        )

    monkeypatch.setattr(provider, "_get", fake_get)
    listed = ListedActivity(
        external_id="99",
        name="Morning",
        sport_type="Ride",
        started_at=datetime(2024, 6, 1, 8, 0, tzinfo=timezone.utc).replace(tzinfo=None),
        duration_s=15,
        distance_m=100,
        elevation_m=2,
        is_cycling=True,
    )
    track = provider.fetch_track("token", listed)
    assert "heartrate" in captured["params"]["keys"]
    assert "watts" in captured["params"]["keys"]
    assert "velocity_smooth" in captured["params"]["keys"]
    parsed = parse_gpx_bytes(track.gpx_bytes)
    assert [p.hr for p in parsed.points] == [138, 146]
    assert [p.power for p in parsed.points] == [190, 220]
    assert [p.speed for p in parsed.points] == [5.0, 6.0]
