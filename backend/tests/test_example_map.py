"""The web app's example map: read-only, only the example rider's travels and their photos."""
import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")
from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from fastapi import HTTPException

from app.api.v1 import example
from app.core.config import settings
from app.services import example_map


def test_only_reads():
    methods = {m for route in example.router.routes for m in route.methods}
    assert methods <= {"GET", "HEAD"}


def test_no_example_rider_is_a_404(monkeypatch):
    monkeypatch.setattr(settings, "EXAMPLE_PROFILE_ID", None)
    with pytest.raises(HTTPException) as err:
        example._example_rider()
    assert err.value.status_code == 404


def test_a_malformed_example_rider_is_none(monkeypatch):
    monkeypatch.setattr(settings, "EXAMPLE_PROFILE_ID", "not-a-uuid")
    assert example_map.example_profile_id() is None


def test_the_example_rider_is_read_from_settings(monkeypatch):
    rider = uuid4()
    monkeypatch.setattr(settings, "EXAMPLE_PROFILE_ID", f" {rider} ")
    assert example._example_rider() == rider


def test_map_features_lose_their_photos():
    collection = {
        "type": "FeatureCollection",
        "features": [
            {"properties": {"id": "a", "media_kind": "image", "media_url": "/x.jpg"}},
            {"properties": {"id": "b"}},
        ],
    }
    out = example_map.without_media(collection)
    assert out["features"][0]["properties"] == {"id": "a"}
    assert out["features"][1]["properties"] == {"id": "b"}


def _db_finding(row):
    db = MagicMock()
    db.query.return_value.join.return_value.filter.return_value.first.return_value = row
    db.query.return_value.filter.return_value.first.return_value = row
    return db


def test_a_ride_outside_a_travel_has_no_detail(monkeypatch):
    called = MagicMock()
    monkeypatch.setattr(example_map, "activity_detail", called)
    assert example_map.example_ride_detail(_db_finding(None), uuid4(), uuid4()) is None
    called.assert_not_called()


def test_a_ride_in_a_travel_has_its_detail(monkeypatch):
    rider = uuid4()
    monkeypatch.setattr(
        example_map, "activity_detail", lambda db, profile, ride: {"owner": profile.id, "id": ride}
    )
    ride = uuid4()
    assert example_map.example_ride_detail(_db_finding(object()), rider, ride) == {
        "owner": rider,
        "id": ride,
    }


def test_someone_elses_travel_is_a_404():
    with pytest.raises(HTTPException) as err:
        example._travel(_db_finding(None), uuid4(), uuid4())
    assert err.value.status_code == 404


def test_travel_rides_lose_their_photos(monkeypatch):
    monkeypatch.setattr(
        example_map,
        "list_story_activities",
        lambda db, story_id, limit, cursor: {"items": [{"id": "a", "media": {"url": "/x"}}]},
    )
    out = example_map.example_travel_rides(MagicMock(), uuid4())
    assert out["items"][0]["media"] is None


def test_a_ride_outside_a_travel_has_no_photos(monkeypatch):
    called = MagicMock()
    monkeypatch.setattr(example_map, "ride_photos", called)
    assert example_map.example_ride_photos(_db_finding(None), uuid4(), uuid4(), MagicMock()) is None
    called.assert_not_called()


def test_a_ride_in_a_travel_shows_its_photos(monkeypatch):
    monkeypatch.setattr(example_map, "ride_photos", lambda db, rider, ride, store: ["photo"])
    assert example_map.example_ride_photos(_db_finding(object()), uuid4(), uuid4(), MagicMock()) == [
        "photo"
    ]
