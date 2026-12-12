"""Photos and videos of a ride or a travel for the web (learnfromdata's Ride Map).

A browser cannot send the bearer token with an <img>, so each item carries `view_url`: a signed
link to the file in the bucket (one hour, like /activities/media/files/{name}'s redirect). Without
a bucket (local runs, tests) it is the API path, which needs the token.
"""
from __future__ import annotations

from uuid import UUID

from lfd_media import MediaStore
from sqlalchemy.orm import Session

from app.core.config import settings
from app.models.activity_media import ActivityMedia
from app.models.user_activity import UserActivity
from app.schemas.activity_media import RidePhoto
from app.services.activity_media import media_sort_key
from app.services.media import upload_key

# A travel of a few months holds a few hundred; the drawer shows them in one strip.
MAX_TRAVEL_PHOTOS = 400


def view_url(store: MediaStore, filename: str) -> str:
    signed = store.signed_url(upload_key(filename))
    return signed or f"{settings.API_V1_STR}/activities/media/files/{filename}"


def to_photo(row: ActivityMedia, store: MediaStore) -> RidePhoto:
    return RidePhoto(
        id=row.id,
        activity_id=row.activity_id,
        kind=row.kind,
        view_url=view_url(store, row.filename),
        captured_at=row.captured_at,
    )


def ride_photos(
    db: Session, profile_id: UUID, activity_id: UUID, store: MediaStore
) -> list[RidePhoto] | None:
    """The rider's own ride's photos in the app's order, or None when the ride is not theirs."""
    ride = (
        db.query(UserActivity.id)
        .filter(UserActivity.id == activity_id, UserActivity.profile_id == profile_id)
        .first()
    )
    if ride is None:
        return None
    rows = (
        db.query(ActivityMedia)
        .filter(ActivityMedia.activity_id == activity_id, ActivityMedia.profile_id == profile_id)
        .all()
    )
    return [to_photo(row, store) for row in sorted(rows, key=media_sort_key)]


def travel_photos(
    db: Session, profile_id: UUID, story_id: UUID, store: MediaStore
) -> list[RidePhoto]:
    """The photos of the rider's rides in a travel, oldest first. The caller checks the travel."""
    rows = (
        db.query(ActivityMedia)
        .join(UserActivity, UserActivity.id == ActivityMedia.activity_id)
        .filter(
            UserActivity.story_id == story_id,
            UserActivity.profile_id == profile_id,
            UserActivity.duplicate_of_id.is_(None),
            ActivityMedia.profile_id == profile_id,
        )
        .order_by(
            UserActivity.started_at.asc().nullslast(),
            ActivityMedia.sort_order.asc(),
            ActivityMedia.captured_at.asc().nullslast(),
            ActivityMedia.created_at.asc(),
        )
        .limit(MAX_TRAVEL_PHOTOS)
        .all()
    )
    return [to_photo(row, store) for row in rows]
