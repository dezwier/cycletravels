from datetime import datetime, timezone
from types import SimpleNamespace

from app.services.providers.komoot import KomootProvider
from app.services.providers.strava import StravaProvider
from app.services.sync_modes import MODE_BACKFILL, MODE_CHECK, MODE_DELTA, stronger_mode
from app.services.sync_watermark import parse_dt


def _strava_row(activity_id, start, sport="Ride"):
    return {
        "id": activity_id,
        "name": f"Ride {activity_id}",
        "sport_type": sport,
        "start_date": start,
        "moving_time": 1000,
        "distance": 1000,
        "total_elevation_gain": 10,
    }


def test_strava_probe_noop_when_watermark_matches(monkeypatch):
    provider = StravaProvider()

    def fake_get(_token, _url, params=None):
        return SimpleNamespace(json=lambda: [_strava_row(99, "2026-09-20T08:00:00Z")])

    monkeypatch.setattr(provider, "_get", fake_get)
    result = provider.probe_changes("token", {"newest_external_id": "99"})
    assert result.needs_sync is False
    assert result.newest_external_id == "99"


def test_strava_probe_needs_sync_when_newest_differs(monkeypatch):
    provider = StravaProvider()

    def fake_get(_token, _url, params=None):
        return SimpleNamespace(json=lambda: [_strava_row(100, "2026-09-21T08:00:00Z")])

    monkeypatch.setattr(provider, "_get", fake_get)
    result = provider.probe_changes("token", {"newest_external_id": "99"})
    assert result.needs_sync is True
    assert result.newest_external_id == "100"


def test_strava_list_honors_after(monkeypatch):
    provider = StravaProvider()
    calls = []

    def fake_get(_token, _url, params=None):
        calls.append(dict(params or {}))
        return SimpleNamespace(json=lambda: [_strava_row(1, "2026-09-21T08:00:00Z")])

    monkeypatch.setattr(provider, "_get", fake_get)
    after = int(datetime(2026, 9, 20, 8, 0, tzinfo=timezone.utc).timestamp())
    page = provider.list_activities("token", {"after": after, "per_page": 1})
    assert calls[0]["after"] == after
    assert calls[0]["per_page"] == 1
    assert page.next_cursor["after"] == after


def test_komoot_probe_compares_newest(monkeypatch):
    provider = KomootProvider()

    def fake_user(_token):
        return "rider"

    monkeypatch.setattr(provider, "_current_user_id", fake_user)

    class _Resp:
        status_code = 200
        headers = {}

        def json(self):
            return {
                "_embedded": {
                    "tours": [
                        {
                            "id": 7,
                            "name": "Tour",
                            "sport": "touringbicycle",
                            "date": "2026-09-21T08:00:00Z",
                            "duration": 1000,
                            "distance": 12000,
                            "elevation_up": 80,
                        }
                    ]
                },
                "_links": {},
            }

    class _Client:
        def __init__(self, *args, **kwargs):
            pass

        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def get(self, *args, **kwargs):
            return _Resp()

    monkeypatch.setattr("app.services.providers.komoot.httpx.Client", _Client)
    matched = provider.probe_changes("token", {"newest_external_id": "7"})
    assert matched.needs_sync is False
    newer = provider.probe_changes("token", {"newest_external_id": "6"})
    assert newer.needs_sync is True


def test_stronger_mode_upgrades_check_to_delta():
    assert stronger_mode(MODE_CHECK, MODE_DELTA) == MODE_DELTA
    assert stronger_mode(MODE_DELTA, MODE_BACKFILL) == MODE_BACKFILL
    assert stronger_mode(MODE_BACKFILL, MODE_CHECK) == MODE_BACKFILL


def test_parse_watermark_datetime():
    assert parse_dt("2026-09-20T08:00:00Z") == datetime(2026, 9, 20, 8, 0, 0)
