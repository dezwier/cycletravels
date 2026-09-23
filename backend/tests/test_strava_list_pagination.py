from datetime import datetime, timezone
from types import SimpleNamespace

from app.services.providers.strava import StravaProvider


def _row(activity_id, start, sport="Ride"):
    return {
        "id": activity_id,
        "name": f"Ride {activity_id}",
        "sport_type": sport,
        "start_date": start,
        "moving_time": 1000,
        "distance": 1000,
        "total_elevation_gain": 10,
    }


def test_list_activities_keeps_going_after_short_page(monkeypatch):
    provider = StravaProvider()
    calls = []

    def fake_get(_token, _url, params=None):
        calls.append(dict(params or {}))
        before = (params or {}).get("before")
        if before is None:
            rows = [_row(i, "2024-06-01T12:00:00Z") for i in range(200)]
            rows[-1]["start_date"] = "2024-01-01T00:00:00Z"
        elif before == int(datetime(2024, 1, 1, tzinfo=timezone.utc).timestamp()):
            rows = [_row(300 + i, "2023-06-01T00:00:00Z") for i in range(50)]
        else:
            rows = []
        return SimpleNamespace(json=lambda: rows)

    monkeypatch.setattr(provider, "_get", fake_get)

    first = provider.list_activities("token", None)
    assert first.done is False
    assert len(first.activities) == 200
    assert first.next_cursor == {"before": int(datetime(2024, 1, 1, tzinfo=timezone.utc).timestamp())}

    second = provider.list_activities("token", first.next_cursor)
    assert second.done is False
    assert len(second.activities) == 50

    third = provider.list_activities("token", second.next_cursor)
    assert third.done is True
    assert third.activities == []
    assert all("page" not in call for call in calls)


def test_list_activities_keeps_after_when_walking_before(monkeypatch):
    provider = StravaProvider()
    calls = []

    def fake_get(_token, _url, params=None):
        calls.append(dict(params or {}))
        return SimpleNamespace(json=lambda: [_row(1, "2024-06-01T12:00:00Z")])

    monkeypatch.setattr(provider, "_get", fake_get)
    page = provider.list_activities("token", {"after": 100, "per_page": 200})
    assert calls[0]["after"] == 100
    assert page.next_cursor["after"] == 100
