"""A rider's picture is one of the shared avatars (learnfromdata shared/account/SPEC.md, Avatars)."""

import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

from datetime import date
from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from lfd_account import AVATAR_IDS, fallback_avatar
from pydantic import ValidationError

from app.api.v1 import profiles
from app.core.dependencies import get_current_profile, get_db
from app.main import app
from app.models.profile import Profile as ProfileModel
from app.schemas.profile import Profile, ProfileUpdate
from app.schemas.story import AuthorInfo
from app.services import profile as profile_service
from app.services.story import story_to_with_author


def _row(**overrides) -> SimpleNamespace:
    fields = dict(
        id=uuid4(), email="r@example.com", user="rider", full_name=None, bio=None, avatar=None,
        joined_since=date(2026, 1, 1), trips_done=0, km_ridden=0.0, elevation_done=0.0,
        countries_done=0, days_ridden=0, tiles_done=0, location=None,
    )
    fields.update(overrides)
    return SimpleNamespace(**fields)


def test_profile_has_an_avatar_and_no_photo():
    assert "avatar" in ProfileModel.__table__.columns
    assert "image_url" not in ProfileModel.__table__.columns
    assert "image_url" not in ProfileUpdate.model_fields
    assert "image_url" not in AuthorInfo.model_fields


def test_stored_avatar_is_returned():
    assert Profile.model_validate(_row(avatar="a07")).avatar == "a07"


@pytest.mark.parametrize("stored", [None, "", "a99", "https://example.com/me.jpg"])
def test_missing_or_unknown_avatar_returns_the_riders_fallback(stored):
    row = _row(avatar=stored)
    assert Profile.model_validate(row).avatar == fallback_avatar(row.id)
    assert fallback_avatar(row.id) in AVATAR_IDS


@pytest.mark.parametrize("value", ["a00", "a25", "A01", "", "https://example.com/me.jpg"])
def test_update_takes_only_known_avatars(value):
    with pytest.raises(ValidationError):
        ProfileUpdate(avatar=value)


def test_update_stores_the_avatar():
    row = _row(avatar=None)
    db = MagicMock()
    db.query.return_value.filter.return_value.first.return_value = row
    profile_service.update_profile(db, row.id, ProfileUpdate(avatar="a12"))
    assert row.avatar == "a12"
    db.commit.assert_called_once()


def test_update_without_avatar_keeps_it():
    row = _row(avatar="a03")
    db = MagicMock()
    db.query.return_value.filter.return_value.first.return_value = row
    profile_service.update_profile(db, row.id, ProfileUpdate(bio="hi"))
    assert row.avatar == "a03"


def test_put_profile_with_unknown_avatar_is_422():
    me = _row()
    app.dependency_overrides[get_current_profile] = lambda: me
    app.dependency_overrides[get_db] = lambda: MagicMock()
    try:
        response = TestClient(app).put(f"/api/v1/profiles/{me.id}", json={"avatar": "nope"})
    finally:
        app.dependency_overrides.clear()
    assert response.status_code == 422


def test_put_profile_sets_avatar_for_the_rider_from_the_token(monkeypatch):
    me = _row()
    monkeypatch.setattr(profiles, "update_profile", lambda db, profile_id, profile_update: _row(
        id=profile_id, avatar=profile_update.avatar))
    app.dependency_overrides[get_current_profile] = lambda: me
    app.dependency_overrides[get_db] = lambda: MagicMock()
    try:
        response = TestClient(app).put(f"/api/v1/profiles/{me.id}", json={"avatar": "a05"})
    finally:
        app.dependency_overrides.clear()
    assert response.status_code == 200
    assert response.json()["avatar"] == "a05"


def test_story_author_carries_the_resolved_avatar():
    author = SimpleNamespace(id=uuid4(), user="rider", avatar=None)
    story = SimpleNamespace(
        id=uuid4(), title="T", summary=None, text=None, latitude=50.0, longitude=4.0, route_id=None,
        time_updated=date(2026, 1, 1), image_url=None, route_color=None,
        profiles=[SimpleNamespace(profile=author)],
    )
    assert story_to_with_author(story).author.avatar == fallback_avatar(author.id)
