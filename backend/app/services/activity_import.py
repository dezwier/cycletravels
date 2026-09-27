from __future__ import annotations

import bisect
from dataclasses import dataclass
from typing import Optional
from uuid import UUID, uuid4

from sqlalchemy.orm import Session

from app.models.user_activity import UserActivity
from app.services.activity_merge import merge_into_canonical
from app.services.country_lookup import country_code_for
from app.services.duplicates import detect_duplicate
from app.services.gpx_parse import (
    ParsedTrack,
    TrackPoint,
    build_parsed_track,
    content_hash,
    geometry_geojson,
    parse_gpx_bytes,
    wall_clock_seconds,
)
from app.services.gpx_storage import get_gpx_storage, gpx_key
from app.services.sensor_profile import (
    contribution_payload,
    hr_profile_from_points,
    incoming_fields,
    power_profile_from_points,
    speed_profile_from_points,
)
from app.services.track_detail import _profile_from_points


@dataclass
class ImportResult:
    status: str  # imported | duplicate | enriched
    activity: UserActivity
    reason: Optional[str] = None


def _remember_elapsed(activity: UserActivity, elapsed: Optional[int]) -> bool:
    if elapsed is None or elapsed <= 0:
        return False
    current = getattr(activity, "elapsed_s", None)
    if current is not None and int(current) >= elapsed:
        return False
    activity.elapsed_s = elapsed
    return True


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
    elapsed_s: Optional[int] = None,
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
        elapsed_s=elapsed_s,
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
    gpx_bytes: Optional[bytes] = None,
    name: Optional[str],
    sport_type: Optional[str],
    started_at,
    duration_s: Optional[int],
    distance_m: Optional[float],
    elevation_m: Optional[float],
    elapsed_s: Optional[int] = None,
) -> ImportResult:
    digest = content_hash(parsed.points)
    elapsed = wall_clock_seconds(elapsed_s, parsed.elapsed_s, duration_s)
    started = started_at or parsed.started_at
    duration = duration_s if duration_s is not None else parsed.duration_s
    distance = distance_m if distance_m is not None else parsed.distance_m
    elevation = elevation_m if elevation_m is not None else parsed.elevation_m
    hr_profile = hr_profile_from_points(parsed.points, distance_m=distance)
    power_profile = power_profile_from_points(parsed.points, distance_m=distance)
    speed_profile = speed_profile_from_points(parsed.points)
    match = detect_duplicate(
        db,
        profile_id,
        provider=provider,
        external_id=external_id,
        digest=digest,
        started_at=started,
        distance_m=distance,
        start_lat=parsed.start_lat,
        start_lng=parsed.start_lng,
        duration_s=duration,
    )
    if match:
        canonical = match.activity
        if match.reason != "external_id" and canonical.duplicate_of_id is not None:
            canonical = (
                db.query(UserActivity)
                .filter(UserActivity.id == canonical.duplicate_of_id)
                .first()
                or match.activity
            )
        if match.reason == "external_id" and match.activity.duplicate_of_id is not None:
            canonical = (
                db.query(UserActivity)
                .filter(UserActivity.id == match.activity.duplicate_of_id)
                .first()
                or match.activity
            )
        changed = merge_into_canonical(
            db,
            canonical,
            provider=provider,
            external_id=external_id,
            parsed=parsed,
            gpx_bytes=gpx_bytes,
            name=name or parsed.name,
            sport_type=sport_type,
            started_at=started,
            duration_s=duration,
            distance_m=distance,
            elevation_m=elevation,
            hr_profile=hr_profile,
            power_profile=power_profile,
            speed_profile=speed_profile,
        )
        if _remember_elapsed(canonical, elapsed):
            db.add(canonical)
            db.commit()
            changed = True
        if match.reason == "external_id":
            return ImportResult(
                status="enriched" if changed else "duplicate",
                activity=canonical,
                reason=match.reason,
            )
        existing_shadow = (
            db.query(UserActivity)
            .filter(
                UserActivity.profile_id == profile_id,
                UserActivity.provider == provider,
                UserActivity.external_id == external_id,
            )
            .first()
        )
        if existing_shadow is None:
            shadow = UserActivity(
                id=uuid4(),
                profile_id=profile_id,
                provider=provider,
                external_id=external_id,
                name=name or parsed.name,
                sport_type=sport_type,
                started_at=started,
                duration_s=duration,
                elapsed_s=elapsed,
                distance_m=distance,
                elevation_m=elevation,
                start_lat=parsed.start_lat,
                start_lng=parsed.start_lng,
                country_code=country_code_for(parsed.start_lat, parsed.start_lng),
                content_hash=digest or None,
                duplicate_of_id=canonical.id,
                visibility="private",
                source_contributions=contribution_payload(
                    provider,
                    external_id,
                    incoming_fields(parsed, hr_profile, power_profile, speed_profile),
                ),
            )
            db.add(shadow)
            db.commit()
            db.refresh(shadow)
        return ImportResult(
            status="enriched" if changed else "duplicate",
            activity=canonical,
            reason=match.reason,
        )

    activity_id = uuid4()
    storage_key = None
    if gpx_bytes and any(point.has_gps for point in parsed.points):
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
        started_at=started,
        duration_s=duration,
        elapsed_s=elapsed,
        distance_m=distance,
        elevation_m=elevation,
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
        hr_profile=hr_profile or None,
        power_profile=power_profile or None,
        speed_profile=speed_profile or None,
        source_contributions=contribution_payload(
            provider,
            external_id,
            incoming_fields(parsed, hr_profile, power_profile, speed_profile),
        ),
        gpx_storage_key=storage_key,
        content_hash=digest or None,
        visibility="private",
    )
    db.add(activity)
    db.commit()
    db.refresh(activity)
    return ImportResult(status="imported", activity=activity)


def import_ingest_activity(
    db: Session,
    *,
    profile_id: UUID,
    provider: str,
    payload,
) -> ImportResult:
    points = _points_from_ingest(payload)
    if not points:
        raise ValueError("Activity has no track or sensor samples")
    parsed = build_parsed_track(points, name=payload.name)
    return import_parsed_track(
        db,
        profile_id=profile_id,
        provider=provider,
        external_id=payload.external_id,
        parsed=parsed,
        gpx_bytes=None,
        name=payload.name or parsed.name,
        sport_type=payload.sport_type,
        started_at=payload.started_at or parsed.started_at,
        duration_s=payload.duration_s if payload.duration_s is not None else parsed.duration_s,
        distance_m=payload.distance_m if payload.distance_m is not None else parsed.distance_m,
        elevation_m=payload.elevation_m if payload.elevation_m is not None else parsed.elevation_m,
    )


def _points_from_ingest(payload) -> list[TrackPoint]:
    points = [
        TrackPoint(
            lat=item.lat,
            lng=item.lng,
            ele=item.ele,
            time=item.time,
            hr=item.hr,
            power=item.power,
        )
        for item in (payload.points or [])
    ]
    hr_by_t = {(sample.t.replace(tzinfo=None) if sample.t.tzinfo else sample.t): sample.value for sample in payload.hr_samples or []}
    power_by_t = {
        (sample.t.replace(tzinfo=None) if sample.t.tzinfo else sample.t): sample.value
        for sample in payload.power_samples or []
    }
    hr_index = _indexed_samples(hr_by_t)
    power_index = _indexed_samples(power_by_t)
    if points:
        for point in points:
            if point.time is None:
                continue
            t = point.time.replace(tzinfo=None) if point.time.tzinfo else point.time
            if point.hr is None and t in hr_by_t:
                point.hr = hr_by_t[t]
            if point.power is None and t in power_by_t:
                point.power = power_by_t[t]
            if point.hr is None:
                point.hr = _nearest_from_index(hr_index, t)
            if point.power is None:
                point.power = _nearest_from_index(power_index, t)
        used_hr = {p.time.replace(tzinfo=None) if p.time and p.time.tzinfo else p.time for p in points if p.hr is not None}
        used_power = {p.time.replace(tzinfo=None) if p.time and p.time.tzinfo else p.time for p in points if p.power is not None}
        extra_times = (set(hr_by_t) | set(power_by_t)) - {p.time.replace(tzinfo=None) if p.time and p.time.tzinfo else p.time for p in points if p.time}
        for t in sorted(extra_times):
            points.append(TrackPoint(time=t, hr=hr_by_t.get(t), power=power_by_t.get(t)))
        _ = used_hr, used_power
        points.sort(key=lambda p: (p.time is None, p.time))
        return points
    times = sorted(set(hr_by_t) | set(power_by_t))
    if payload.started_at and not times:
        started = payload.started_at.replace(tzinfo=None) if payload.started_at.tzinfo else payload.started_at
        return [TrackPoint(time=started)]
    return [
        TrackPoint(time=t, hr=hr_by_t.get(t), power=power_by_t.get(t))
        for t in times
    ]


def _indexed_samples(samples: dict) -> list[tuple]:
    return sorted(samples.items(), key=lambda item: item[0])


def _nearest_from_index(index: list[tuple], time, max_seconds: int = 5) -> Optional[float]:
    """Nearest sample within max_seconds. Index must be sorted by time."""
    if not index:
        return None
    pos = bisect.bisect_left(index, (time, float("-inf")))
    best = None
    best_dt = None
    for candidate in (pos - 1, pos):
        if candidate < 0 or candidate >= len(index):
            continue
        sample_t, value = index[candidate]
        delta = abs((sample_t - time).total_seconds())
        if delta > max_seconds:
            continue
        if best_dt is None or delta < best_dt:
            best = value
            best_dt = delta
    return best
