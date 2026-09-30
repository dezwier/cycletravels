"""Union-merge duplicate rides across providers into one canonical record."""

from __future__ import annotations

from typing import Optional
from uuid import UUID

from sqlalchemy.orm import Session

from app.models.user_activity import UserActivity
from app.services.country_lookup import country_code_for
from app.services.gpx_parse import ParsedTrack, geometry_geojson
from app.services.gpx_storage import get_gpx_storage, gpx_key
from app.services.sensor_profile import (
    FIELD_ELEVATION,
    FIELD_GPS,
    FIELD_HR,
    FIELD_POWER,
    FIELD_SPEED,
    align_samples_to_points,
    has_series,
    incoming_fields,
    merge_contributions,
    realign_profile_to_points,
    samples_from_points,
    speed_profile_is_current,
    stamp_speed_profile,
)
from app.services.track_detail import _profile_from_points


def gps_point_count(parsed: ParsedTrack) -> int:
    return sum(1 for point in parsed.points if point.has_gps)


def stored_gps_count(activity: UserActivity) -> int:
    geometry = activity.geometry_simplified
    if isinstance(geometry, dict):
        coords = geometry.get("coordinates")
        if isinstance(coords, list):
            return len(coords)
    return 0


def merge_into_canonical(
    db: Session,
    canonical: UserActivity,
    *,
    provider: str,
    external_id: str,
    parsed: ParsedTrack,
    gpx_bytes: Optional[bytes],
    name: Optional[str],
    sport_type: Optional[str],
    started_at,
    duration_s: Optional[int],
    distance_m: Optional[float],
    elevation_m: Optional[float],
    hr_profile: list[dict],
    power_profile: list[dict],
    speed_profile: Optional[list[dict]] = None,
) -> bool:
    """Copy missing or better pieces onto the canonical ride. Returns True if changed."""
    changed = False
    incoming_gps = gps_point_count(parsed)
    stored_gps = stored_gps_count(canonical)
    take_gps = incoming_gps >= 2 and (stored_gps < 2 or incoming_gps > stored_gps * 1.15)

    if take_gps:
        if gpx_bytes:
            storage_key = canonical.gpx_storage_key or gpx_key(canonical.profile_id, canonical.id)
            get_gpx_storage().put(storage_key, gpx_bytes)
            canonical.gpx_storage_key = storage_key
        geometry = geometry_geojson(parsed.points)
        if geometry:
            canonical.geometry_simplified = geometry
        profile_samples, _, loss = _profile_from_points(parsed.points)
        if profile_samples:
            canonical.elevation_profile = profile_samples
            canonical.elevation_loss_m = loss
        canonical.start_lat = parsed.start_lat
        canonical.start_lng = parsed.start_lng
        canonical.min_lat = parsed.min_lat
        canonical.max_lat = parsed.max_lat
        canonical.min_lng = parsed.min_lng
        canonical.max_lng = parsed.max_lng
        if parsed.start_lat is not None and parsed.start_lng is not None:
            canonical.country_code = country_code_for(parsed.start_lat, parsed.start_lng)
        if has_series(canonical.hr_profile):
            remapped = realign_profile_to_points(
                canonical.hr_profile,
                "bpm",
                parsed.points,
                started_at=canonical.started_at or started_at or parsed.started_at,
                distance_m=distance_m or parsed.distance_m or canonical.distance_m,
            )
            if remapped:
                canonical.hr_profile = remapped
        if has_series(canonical.power_profile):
            remapped = realign_profile_to_points(
                canonical.power_profile,
                "w",
                parsed.points,
                started_at=canonical.started_at or started_at or parsed.started_at,
                distance_m=distance_m or parsed.distance_m or canonical.distance_m,
            )
            if remapped:
                canonical.power_profile = remapped
        if has_series(canonical.speed_profile):
            remapped = realign_profile_to_points(
                canonical.speed_profile,
                "kmh",
                parsed.points,
                started_at=canonical.started_at or started_at or parsed.started_at,
                distance_m=distance_m or parsed.distance_m or canonical.distance_m,
            )
            if remapped:
                canonical.speed_profile = stamp_speed_profile(remapped)
        changed = True

    target_points = parsed.points if take_gps or incoming_gps >= 2 else _canonical_points(canonical)
    target_distance = (
        (distance_m if take_gps else None)
        or canonical.distance_m
        or parsed.distance_m
        or distance_m
    )

    incoming_hr = hr_profile
    if incoming_hr and target_points and not take_gps:
        remapped = align_samples_to_points(
            samples_from_points(parsed.points, "hr"),
            target_points,
            "bpm",
            distance_m=target_distance,
        )
        if remapped:
            incoming_hr = remapped
    if _prefer_series(canonical.hr_profile, incoming_hr):
        canonical.hr_profile = incoming_hr
        changed = True

    incoming_power = power_profile
    if incoming_power and target_points and not take_gps:
        remapped = align_samples_to_points(
            samples_from_points(parsed.points, "power"),
            target_points,
            "w",
            distance_m=target_distance,
        )
        if remapped:
            incoming_power = remapped
    if _prefer_series(canonical.power_profile, incoming_power):
        canonical.power_profile = incoming_power
        changed = True

    incoming_speed = list(speed_profile or [])
    if incoming_speed and target_points and not take_gps:
        remapped = realign_profile_to_points(
            incoming_speed,
            "kmh",
            target_points,
            started_at=started_at or parsed.started_at,
            distance_m=target_distance,
        )
        if remapped:
            incoming_speed = stamp_speed_profile(remapped)
    if _prefer_series(canonical.speed_profile, incoming_speed) or (
        has_series(incoming_speed) and not speed_profile_is_current(canonical.speed_profile)
    ):
        canonical.speed_profile = incoming_speed
        changed = True

    if not (canonical.name or "").strip() and name:
        canonical.name = name
        changed = True
    if not canonical.sport_type and sport_type:
        canonical.sport_type = sport_type
        changed = True
    if canonical.started_at is None and (started_at or parsed.started_at):
        canonical.started_at = started_at or parsed.started_at
        changed = True
    if canonical.duration_s is None and (duration_s or parsed.duration_s):
        canonical.duration_s = duration_s if duration_s is not None else parsed.duration_s
        changed = True

    incoming_distance = distance_m if distance_m is not None else parsed.distance_m
    if incoming_distance:
        if canonical.distance_m is None or (take_gps and incoming_gps >= 2):
            canonical.distance_m = incoming_distance
            changed = True
    incoming_elevation = elevation_m if elevation_m is not None else parsed.elevation_m
    if incoming_elevation and (canonical.elevation_m is None or take_gps):
        canonical.elevation_m = incoming_elevation
        changed = True

    fields = incoming_fields(parsed, hr_profile, power_profile, speed_profile)
    if take_gps and FIELD_GPS not in fields:
        fields.append(FIELD_GPS)
    if take_gps and FIELD_ELEVATION not in fields and canonical.elevation_profile:
        fields.append(FIELD_ELEVATION)
    if _prefer_series([], incoming_hr) or (has_series(incoming_hr) and canonical.hr_profile == incoming_hr):
        if FIELD_HR not in fields:
            fields.append(FIELD_HR)
    if _prefer_series([], incoming_power) or (
        has_series(incoming_power) and canonical.power_profile == incoming_power
    ):
        if FIELD_POWER not in fields:
            fields.append(FIELD_POWER)
    if _prefer_series([], incoming_speed) or (
        has_series(incoming_speed) and canonical.speed_profile == incoming_speed
    ):
        if FIELD_SPEED not in fields:
            fields.append(FIELD_SPEED)

    merged = merge_contributions(
        canonical.source_contributions,
        {
            provider: {
                "external_id": external_id,
                "fields": sorted(set(fields)),
                "sensors_fetched": True,
            }
        },
    )
    if merged != (canonical.source_contributions or {}):
        canonical.source_contributions = merged
        changed = True

    if changed:
        db.add(canonical)
        db.commit()
        db.refresh(canonical)
    return changed


def mark_sensors_fetched(db: Session, activity: UserActivity, provider: str, external_id: str) -> None:
    merged = merge_contributions(
        activity.source_contributions,
        {provider: {"external_id": external_id, "fields": [], "sensors_fetched": True}},
    )
    if merged != (activity.source_contributions or {}):
        activity.source_contributions = merged
        db.add(activity)
        db.commit()


def unlink_provider_activity(
    db: Session,
    profile_id: UUID,
    provider: str,
    external_id: str,
) -> bool:
    row = (
        db.query(UserActivity)
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.provider == provider,
            UserActivity.external_id == external_id,
        )
        .first()
    )
    if row is None:
        return False
    storage = get_gpx_storage()
    if row.duplicate_of_id is not None:
        canonical = (
            db.query(UserActivity).filter(UserActivity.id == row.duplicate_of_id).first()
        )
        if canonical is not None:
            contrib = dict(canonical.source_contributions or {})
            dropped = set((contrib.get(provider) or {}).get("fields") or [])
            remaining = {key: value for key, value in contrib.items() if key != provider}
            keep_fields: set[str] = set()
            for payload in remaining.values():
                keep_fields.update((payload or {}).get("fields") or [])
            _strip_exclusive_fields(canonical, dropped - keep_fields)
            canonical.source_contributions = remaining or None
            db.add(canonical)
        db.delete(row)
        db.commit()
        return True
    contrib = dict(row.source_contributions or {})
    remaining = {key: value for key, value in contrib.items() if key != provider}
    if remaining:
        dropped = set((contrib.get(provider) or {}).get("fields") or [])
        keep_fields = set()
        for payload in remaining.values():
            keep_fields.update((payload or {}).get("fields") or [])
        _strip_exclusive_fields(row, dropped - keep_fields)
        other_provider, payload = next(iter(remaining.items()))
        row.provider = other_provider
        if payload.get("external_id"):
            row.external_id = payload["external_id"]
        row.source_contributions = remaining
        db.add(row)
        db.commit()
        return True
    shadows = db.query(UserActivity).filter(UserActivity.duplicate_of_id == row.id).all()
    for shadow in shadows:
        db.delete(shadow)
    if row.gpx_storage_key:
        storage.delete(row.gpx_storage_key)
    db.delete(row)
    db.commit()
    return True


def delete_provider_activities(db: Session, profile_id: UUID, provider: str) -> int:
    rows = (
        db.query(UserActivity)
        .filter(UserActivity.profile_id == profile_id)
        .all()
    )
    storage = get_gpx_storage()
    deleted = 0
    provider_rows = [row for row in rows if row.provider == provider]
    others = [row for row in rows if row.provider != provider]

    for row in others:
        contrib = dict(row.source_contributions or {})
        if provider not in contrib:
            continue
        dropped = set((contrib.get(provider) or {}).get("fields") or [])
        remaining = {key: value for key, value in contrib.items() if key != provider}
        keep_fields: set[str] = set()
        for payload in remaining.values():
            keep_fields.update((payload or {}).get("fields") or [])
        _strip_exclusive_fields(row, dropped - keep_fields)
        row.source_contributions = remaining or None
        db.add(row)

    for row in provider_rows:
        contrib = dict(row.source_contributions or {})
        remaining = {key: value for key, value in contrib.items() if key != provider}
        if row.duplicate_of_id is None and remaining:
            dropped = set((contrib.get(provider) or {}).get("fields") or [])
            keep_fields: set[str] = set()
            for payload in remaining.values():
                keep_fields.update((payload or {}).get("fields") or [])
            _strip_exclusive_fields(row, dropped - keep_fields)
            other_provider, payload = next(iter(remaining.items()))
            new_external = payload.get("external_id")
            if new_external:
                conflict = (
                    db.query(UserActivity)
                    .filter(
                        UserActivity.profile_id == profile_id,
                        UserActivity.provider == other_provider,
                        UserActivity.external_id == new_external,
                        UserActivity.id != row.id,
                    )
                    .first()
                )
                if conflict is not None:
                    db.delete(conflict)
                    deleted += 1
            row.provider = other_provider
            if new_external:
                row.external_id = new_external
            row.source_contributions = remaining
            db.add(row)
            continue
        shadows = (
            db.query(UserActivity)
            .filter(UserActivity.duplicate_of_id == row.id)
            .all()
        )
        for shadow in shadows:
            db.delete(shadow)
            deleted += 1
        if row.gpx_storage_key:
            storage.delete(row.gpx_storage_key)
        db.delete(row)
        deleted += 1

    db.commit()
    return deleted


def _strip_exclusive_fields(row: UserActivity, fields: set[str]) -> None:
    if FIELD_HR in fields:
        row.hr_profile = None
    if FIELD_POWER in fields:
        row.power_profile = None
    if FIELD_SPEED in fields:
        row.speed_profile = None
    if FIELD_GPS in fields:
        row.geometry_simplified = None
        row.gpx_storage_key = None
        row.min_lat = row.max_lat = row.min_lng = row.max_lng = None
        row.start_lat = row.start_lng = None
    if FIELD_ELEVATION in fields:
        row.elevation_profile = None
        row.elevation_loss_m = None
        if FIELD_GPS in fields:
            row.elevation_m = None


def _prefer_series(existing, incoming) -> bool:
    if not has_series(incoming):
        return False
    if not has_series(existing):
        return True
    return len(incoming) > len(existing) * 1.15


def _canonical_points(activity: UserActivity) -> list:
    key = activity.gpx_storage_key
    if not key:
        return []
    from app.services.track_detail import _gpx_points

    return _gpx_points(key)
