"""Ride photos for the web: links a browser opens without the bearer token."""
import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")
from datetime import datetime
from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

from app.services import ride_photos


def _row(name="a.webp"):
    return SimpleNamespace(
        id=uuid4(), activity_id=uuid4(), kind="image", filename=name,
        captured_at=datetime(2025, 5, 1), sort_order=0, created_at=datetime(2025, 5, 1),
    )


def test_a_bucket_gives_a_signed_link():
    store = MagicMock()
    store.signed_url.return_value = "https://bucket/uploads/a.webp?sig"
    photo = ride_photos.to_photo(_row(), store)
    assert photo.view_url == "https://bucket/uploads/a.webp?sig"
    store.signed_url.assert_called_once_with("uploads/a.webp")


def test_without_a_bucket_the_api_path():
    store = MagicMock()
    store.signed_url.return_value = None
    assert ride_photos.to_photo(_row("b.mp4"), store).view_url == "/api/v1/activities/media/files/b.mp4"


def test_someone_elses_ride_has_no_photos():
    db = MagicMock()
    db.query.return_value.filter.return_value.first.return_value = None
    assert ride_photos.ride_photos(db, uuid4(), uuid4(), MagicMock()) is None
