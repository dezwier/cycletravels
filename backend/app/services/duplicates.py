from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Optional
from uuid import UUID

from sqlalchemy.orm import Session

from app.models.user_activity import UserActivity
from app.services.gpx_parse import haversine_m

FUZZY_TIME_WINDOW = timedelta(minutes=2)
FUZZY_DISTANCE_RATIO = 0.02
FUZZY_START_M = 50.0


@dataclass
class DuplicateMatch:
    activity: UserActivity
    reason: str  # external_id | content_hash | fuzzy


def find_by_external_id(
    db: Session, profile_id: UUID, provider: str, external_id: str
) -> Optional[UserActivity]:
    return (
        db.query(UserActivity)
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.provider == provider,
            UserActivity.external_id == external_id,
        )
        .first()
    )


def find_by_content_hash(
    db: Session, profile_id: UUID, digest: str
) -> Optional[UserActivity]:
    return (
        db.query(UserActivity)
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.content_hash == digest,
            UserActivity.duplicate_of_id.is_(None),
        )
        .first()
    )


def find_fuzzy_duplicate(
    db: Session,
    profile_id: UUID,
    *,
    started_at: Optional[datetime],
    distance_m: Optional[float],
    start_lat: Optional[float],
    start_lng: Optional[float],
    exclude_provider: Optional[str] = None,
) -> Optional[UserActivity]:
    if started_at is None or distance_m is None or start_lat is None or start_lng is None:
        return None
    q = db.query(UserActivity).filter(
        UserActivity.profile_id == profile_id,
        UserActivity.duplicate_of_id.is_(None),
        UserActivity.started_at.isnot(None),
        UserActivity.started_at >= started_at - FUZZY_TIME_WINDOW,
        UserActivity.started_at <= started_at + FUZZY_TIME_WINDOW,
    )
    if exclude_provider:
        q = q.filter(UserActivity.provider != exclude_provider)
    for other in q.all():
        if other.distance_m is None or other.start_lat is None or other.start_lng is None:
            continue
        if distance_m <= 0 or other.distance_m <= 0:
            continue
        ratio = abs(other.distance_m - distance_m) / max(distance_m, other.distance_m)
        if ratio > FUZZY_DISTANCE_RATIO:
            continue
        if haversine_m(start_lat, start_lng, other.start_lat, other.start_lng) > FUZZY_START_M:
            continue
        return other
    return None


def detect_duplicate(
    db: Session,
    profile_id: UUID,
    *,
    provider: str,
    external_id: str,
    digest: str,
    started_at: Optional[datetime],
    distance_m: Optional[float],
    start_lat: Optional[float],
    start_lng: Optional[float],
) -> Optional[DuplicateMatch]:
    existing = find_by_external_id(db, profile_id, provider, external_id)
    if existing:
        return DuplicateMatch(existing, "external_id")
    hashed = find_by_content_hash(db, profile_id, digest)
    if hashed:
        return DuplicateMatch(hashed, "content_hash")
    fuzzy = find_fuzzy_duplicate(
        db,
        profile_id,
        started_at=started_at,
        distance_m=distance_m,
        start_lat=start_lat,
        start_lng=start_lng,
        exclude_provider=provider,
    )
    if fuzzy:
        return DuplicateMatch(fuzzy, "fuzzy")
    return None
