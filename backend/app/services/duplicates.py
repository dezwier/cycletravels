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
OVERLAP_START_WINDOW = timedelta(minutes=5)
OVERLAP_MIN = 0.70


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


def find_time_overlap_duplicate(
    db: Session,
    profile_id: UUID,
    *,
    started_at: Optional[datetime],
    duration_s: Optional[int],
    exclude_provider: Optional[str] = None,
) -> Optional[UserActivity]:
    if started_at is None or duration_s is None or duration_s <= 0:
        return None
    window = max(duration_s, int(OVERLAP_START_WINDOW.total_seconds()))
    incoming_end = started_at + timedelta(seconds=duration_s)
    q = db.query(UserActivity).filter(
        UserActivity.profile_id == profile_id,
        UserActivity.duplicate_of_id.is_(None),
        UserActivity.started_at.isnot(None),
        UserActivity.started_at >= started_at - timedelta(seconds=window),
        UserActivity.started_at <= started_at + timedelta(seconds=window),
    )
    if exclude_provider:
        q = q.filter(UserActivity.provider != exclude_provider)
    best = None
    best_ratio = 0.0
    for other in q.all():
        other_dur = other.duration_s
        if other_dur is None or other_dur <= 0:
            continue
        other_end = other.started_at + timedelta(seconds=other_dur)
        overlap = (min(incoming_end, other_end) - max(started_at, other.started_at)).total_seconds()
        if overlap <= 0:
            continue
        ratio = overlap / min(duration_s, other_dur)
        if ratio >= OVERLAP_MIN and ratio > best_ratio:
            best = other
            best_ratio = ratio
    return best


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
    duration_s: Optional[int] = None,
) -> Optional[DuplicateMatch]:
    existing = find_by_external_id(db, profile_id, provider, external_id)
    if existing:
        return DuplicateMatch(existing, "external_id")
    if digest:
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
    overlap = find_time_overlap_duplicate(
        db,
        profile_id,
        started_at=started_at,
        duration_s=duration_s,
        exclude_provider=provider,
    )
    if overlap:
        return DuplicateMatch(overlap, "time_overlap")
    return None
