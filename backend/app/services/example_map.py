"""The web app's example map: what a visitor who is not signed in sees.

One rider (settings.EXAMPLE_PROFILE_ID) lends their travels: the travels and the rides grouped
into them, read-only, with their photos and the travels' images. Rides outside a travel (the
everyday ones from home) stay private, photos included.
"""
from __future__ import annotations

from types import SimpleNamespace
from typing import Any, Optional
from uuid import UUID

from lfd_media import MediaStore
from sqlalchemy.orm import Session, contains_eager

from app.core.config import settings
from app.models.story import Story
from app.models.story_profile import StoryProfile
from app.models.user_activity import UserActivity
from app.schemas.activity_media import RidePhoto
from app.services.activity_list import MAX_LIMIT, list_story_activities
from app.services.activity_map import feature_collection
from app.services.activity_stats import get_story_stats
from app.services.story import (
    MAX_STORY_LIMIT,
    get_story_with_author,
    list_stories_with_authors,
    story_member_aggregates,
    story_to_with_author,
)
from app.services.ride_photos import ride_photos, travel_photos
from app.services.track_detail import activity_detail

_MEDIA_PROPERTIES = ("media_kind", "media_url")


def example_profile_id() -> Optional[UUID]:
    raw = (settings.EXAMPLE_PROFILE_ID or "").strip()
    if not raw:
        return None
    try:
        return UUID(raw)
    except ValueError:
        return None


def without_media(collection: dict) -> dict:
    for feature in collection.get("features", []):
        props = feature.get("properties") or {}
        for key in _MEDIA_PROPERTIES:
            props.pop(key, None)
    return collection


def example_map(db: Session, profile_id: UUID) -> dict:
    rows = (
        db.query(UserActivity)
        .join(Story, Story.id == UserActivity.story_id)
        .options(contains_eager(UserActivity.story))
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.duplicate_of_id.is_(None),
            UserActivity.geometry_simplified.isnot(None),
            Story.kind == "travel",
        )
        .order_by(UserActivity.created_at.asc())
        .all()
    )
    return without_media(feature_collection(rows, {}))


def example_travels(db: Session, profile_id: UUID) -> dict:
    result = list_stories_with_authors(
        db, limit=MAX_STORY_LIMIT, profile_id=profile_id, kind="travel"
    )
    return result


def example_travel(db: Session, profile_id: UUID, story_id: UUID) -> Optional[Story]:
    """The travel if it is one of the example rider's, else None."""
    owned = (
        db.query(StoryProfile)
        .filter(StoryProfile.story_id == story_id, StoryProfile.profile_id == profile_id)
        .first()
    )
    if owned is None:
        return None
    story = get_story_with_author(db=db, story_id=story_id)
    if story is None or (getattr(story, "kind", None) or "travel") != "travel":
        return None
    return story


def example_travel_out(db: Session, story: Story) -> Any:
    last_at, first_at, distance_m = story_member_aggregates(db, story)
    return story_to_with_author(
        story, last_activity_at=last_at, first_activity_at=first_at, distance_m=distance_m
    )


def example_travel_stats(db: Session, story_id: UUID) -> Any:
    return get_story_stats(db, story_id)


def example_travel_rides(
    db: Session, story_id: UUID, *, limit: int = MAX_LIMIT, cursor: Optional[str] = None
) -> dict:
    result = list_story_activities(db, story_id, limit=limit, cursor=cursor)
    for item in result.get("items", []):
        if isinstance(item, dict):
            item["media"] = None
    return result


def in_example_travel(db: Session, profile_id: UUID, activity_id: UUID) -> bool:
    """Whether the ride is the example rider's and in one of their travels."""
    return (
        db.query(UserActivity.id)
        .join(Story, Story.id == UserActivity.story_id)
        .filter(
            UserActivity.id == activity_id,
            UserActivity.profile_id == profile_id,
            Story.kind == "travel",
        )
        .first()
    ) is not None


def example_ride_detail(db: Session, profile_id: UUID, activity_id: UUID) -> Optional[dict]:
    """A ride's detail when it belongs to one of the example rider's travels."""
    if not in_example_travel(db, profile_id, activity_id):
        return None
    return activity_detail(db, SimpleNamespace(id=profile_id), activity_id)


def example_ride_photos(
    db: Session, profile_id: UUID, activity_id: UUID, store: MediaStore
) -> Optional[list[RidePhoto]]:
    if not in_example_travel(db, profile_id, activity_id):
        return None
    return ride_photos(db, profile_id, activity_id, store)


def example_travel_photos(
    db: Session, profile_id: UUID, story_id: UUID, store: MediaStore
) -> list[RidePhoto]:
    """The caller has checked the travel (example_travel)."""
    return travel_photos(db, profile_id, story_id, store)
