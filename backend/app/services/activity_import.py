from __future__ import annotations

from dataclasses import dataclass
from typing import Optional
from uuid import UUID, uuid4

from sqlalchemy.orm import Session

from app.models.user_activity import UserActivity
from app.services.country_lookup import country_code_for
from app.services.duplicates import detect_duplicate
from app.services.gpx_parse import (
    ParsedTrack,
    content_hash,
    geometry_geojson,
    parse_gpx_bytes,
)
from app.services.gpx_storage import get_gpx_storage, gpx_key
from app.services.track_detail import _profile_from_points


@dataclass
class ImportResult:
    status: str  # imported | duplicate
    activity: UserActivity
    reason: Optional[str] = None


def import_gpx(
    db: Session,
    *,
    profile_id: UUID,
    provider: str,
    external_id: str,
    gpx_bytes: bytes,
    name: Optional[str] = None,
    sport_type: Optional[str] = None,
    started_at=None,
    duration_s: Optional[int] = None,
    distance_m: Optional[float] = None,
    elevation_m: Optional[float] = None,
) -> ImportResult:
    parsed = parse_gpx_bytes(gpx_bytes)
    return import_parsed_track(
        db,
        profile_id=profile_id,
        provider=provider,
        external_id=external_id,
        parsed=parsed,
        gpx_bytes=gpx_bytes,
        name=name or parsed.name,
        sport_type=sport_type,
        started_at=started_at or parsed.started_at,
        duration_s=duration_s if duration_s is not None else parsed.duration_s,
        distance_m=distance_m if distance_m is not None else parsed.distance_m,
        elevation_m=elevation_m if elevation_m is not None else parsed.elevation_m,
    )


def import_parsed_track(
    db: Session,
    *,
    profile_id: UUID,
    provider: str,
    external_id: str,
    parsed: ParsedTrack,
    gpx_bytes: bytes,
    name: Optional[str],
    sport_type: Optional[str],
    started_at,
    duration_s: Optional[int],
    distance_m: Optional[float],
    elevation_m: Optional[float],
) -> ImportResult:
    digest = content_hash(parsed.points)
    match = detect_duplicate(
        db,
        profile_id,
        provider=provider,
        external_id=external_id,
        digest=digest,
        started_at=started_at or parsed.started_at,
        distance_m=distance_m if distance_m is not None else parsed.distance_m,
        start_lat=parsed.start_lat,
        start_lng=parsed.start_lng,
    )
    if match and match.reason == "external_id":
        return ImportResult(status="duplicate", activity=match.activity, reason=match.reason)

    if match:
        activity = UserActivity(
            id=uuid4(),
            profile_id=profile_id,
            provider=provider,
            external_id=external_id,
            name=name or parsed.name,
            sport_type=sport_type,
            started_at=started_at or parsed.started_at,
            duration_s=duration_s,
            distance_m=distance_m if distance_m is not None else parsed.distance_m,
            elevation_m=elevation_m if elevation_m is not None else parsed.elevation_m,
            start_lat=parsed.start_lat,
            start_lng=parsed.start_lng,
            country_code=country_code_for(parsed.start_lat, parsed.start_lng),
            content_hash=digest,
            duplicate_of_id=match.activity.id,
            visibility="private",
        )
        db.add(activity)
        db.commit()
        db.refresh(activity)
        return ImportResult(status="duplicate", activity=activity, reason=match.reason)

    activity_id = uuid4()
    storage_key = gpx_key(profile_id, activity_id)
    get_gpx_storage().put(storage_key, gpx_bytes)
    profile_samples, _, loss = _profile_from_points(parsed.points)
    activity = UserActivity(
        id=activity_id,
        profile_id=profile_id,
        provider=provider,
        external_id=external_id,
        name=name or parsed.name,
        sport_type=sport_type,
        started_at=started_at or parsed.started_at,
        duration_s=duration_s if duration_s is not None else parsed.duration_s,
        distance_m=distance_m if distance_m is not None else parsed.distance_m,
        elevation_m=elevation_m if elevation_m is not None else parsed.elevation_m,
        start_lat=parsed.start_lat,
        start_lng=parsed.start_lng,
        country_code=country_code_for(parsed.start_lat, parsed.start_lng),
        min_lat=parsed.min_lat,
        max_lat=parsed.max_lat,
        min_lng=parsed.min_lng,
        max_lng=parsed.max_lng,
        geometry_simplified=geometry_geojson(parsed.points),
        elevation_profile=profile_samples or None,
        elevation_loss_m=loss,
        gpx_storage_key=storage_key,
        content_hash=digest,
        visibility="private",
    )
    db.add(activity)
    db.commit()
    db.refresh(activity)
    return ImportResult(status="imported", activity=activity)
