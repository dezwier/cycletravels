"""GPX files live in the app's media store (``app.services.media``)."""
from __future__ import annotations

from lfd_media import MediaStore

from app.services.media import get_media


def get_gpx_storage() -> MediaStore:
    return get_media()


def gpx_key(profile_id, activity_id) -> str:
    return f"gpx/{profile_id}/{activity_id}.gpx"
