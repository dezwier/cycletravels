"""Read-only geometry, elevation, and surface for one ride or saved route."""

from __future__ import annotations

from typing import Optional
from uuid import UUID

from sqlalchemy.orm import Session

from app.models.profile import Profile
from app.models.user_activity import UserActivity
from app.services.gpx_parse import elapsed_span_s, haversine_m, parse_gpx_bytes
from app.services.gpx_storage import get_gpx_storage
from app.services.route_builder import (
    downsample_elevation_profile,
    elevation_gain_loss,
    match_surface,
    paint_profile,
)
from app.services.sensor_profile import (
    has_series,
    hr_profile_from_points,
    power_profile_from_points,
    speed_profile_from_points,
    speed_profile_is_current,
)
from app.services.route_gpx import owned_gpx_route
from app.services.surface import surface_mix_from_samples


def activity_detail(db: Session, profile: Profile, activity_id: UUID) -> Optional[dict]:
    row = (
        db.query(UserActivity)
        .filter(UserActivity.id == activity_id, UserActivity.profile_id == profile.id)
        .one_or_none()
    )
    if row is None:
        return None
    elapsed = _remember_elapsed(db, row)
    samples, gain, loss, coordinates, profile_missing = _resolve_track(
        row,
        stored_gain=row.elevation_m,
        stored_loss=row.elevation_loss_m,
    )
    hr_profile, power_profile, speed_profile = _resolve_sensors(row, points_hint=None)
    if not samples:
        _commit_sensor_cache(db, row, hr_profile, power_profile, speed_profile)
        return _payload(
            kind="ride",
            id=row.id,
            name=row.name or "Ride",
            distance_m=row.distance_m,
            duration_s=row.duration_s,
            elapsed_s=elapsed,
            elevation_m=row.elevation_m,
            elevation_loss_m=loss,
            coordinates=coordinates,
            waypoints=_endpoints(coordinates),
            elevation_profile=[],
            hr_profile=hr_profile,
            power_profile=power_profile,
            speed_profile=speed_profile,
            surface_mix=[],
            builder_prefs=None,
            min_lat=row.min_lat,
            max_lat=row.max_lat,
            min_lng=row.min_lng,
            max_lng=row.max_lng,
        )
    painted, mix, fresh_cache = _paint_or_match(
        samples,
        row.surface_profile if isinstance(row.surface_profile, dict) else None,
        row.surface_mix if isinstance(row.surface_mix, list) else None,
        coordinates,
    )
    _commit_track_cache(
        db,
        row,
        painted=painted,
        mix=mix,
        loss=loss,
        fresh_cache=fresh_cache,
        profile_missing=profile_missing,
    )
    _commit_sensor_cache(db, row, hr_profile, power_profile, speed_profile)
    return _payload(
        kind="ride",
        id=row.id,
        name=row.name or "Ride",
        distance_m=row.distance_m,
        duration_s=row.duration_s,
        elapsed_s=elapsed,
        elevation_m=row.elevation_m if row.elevation_m is not None else gain,
        elevation_loss_m=loss if loss is not None else row.elevation_loss_m,
        coordinates=coordinates,
        waypoints=_endpoints(coordinates),
        elevation_profile=painted,
        hr_profile=hr_profile,
        power_profile=power_profile,
        speed_profile=speed_profile,
        surface_mix=mix,
        builder_prefs=None,
        min_lat=row.min_lat,
        max_lat=row.max_lat,
        min_lng=row.min_lng,
        max_lng=row.max_lng,
    )


def route_detail(db: Session, profile: Profile, route_id: UUID) -> Optional[dict]:
    row = owned_gpx_route(db, profile.id, route_id)
    if row is None:
        return None
    stored_gain = row.elevation_gain_m if row.elevation_gain_m is not None else row.elevation
    samples, gain, loss, coordinates, profile_missing = _resolve_track(
        row,
        stored_gain=stored_gain,
        stored_loss=row.elevation_loss_m,
    )
    if gain is None:
        gain = stored_gain
    if loss is None:
        loss = row.elevation_loss_m
    painted, mix, fresh_cache = _paint_or_match(
        samples,
        row.surface_profile if isinstance(row.surface_profile, dict) else None,
        row.surface_mix if isinstance(row.surface_mix, list) else None,
        coordinates,
    )
    _commit_track_cache(
        db,
        row,
        painted=painted,
        mix=mix,
        loss=loss,
        fresh_cache=fresh_cache,
        profile_missing=profile_missing,
    )
    waypoints = (
        row.waypoints
        if isinstance(row.waypoints, list) and len(row.waypoints) >= 2
        else _endpoints(coordinates)
    )
    return _payload(
        kind="route",
        id=row.id,
        name=row.title or "Route",
        distance_m=row.distance_m if row.distance_m is not None else (
            (row.length or 0) * 1000 if row.length else None
        ),
        duration_s=row.duration_s,
        elevation_m=gain,
        elevation_loss_m=loss,
        coordinates=coordinates,
        waypoints=waypoints,
        elevation_profile=painted,
        hr_profile=[],
        power_profile=[],
        speed_profile=[],
        surface_mix=mix,
        builder_prefs=row.builder_prefs if isinstance(row.builder_prefs, dict) else None,
        min_lat=row.min_lat,
        max_lat=row.max_lat,
        min_lng=row.min_lng,
        max_lng=row.max_lng,
    )


def _resolve_track(row, *, stored_gain, stored_loss):
    stored = _stored_list(getattr(row, "elevation_profile", None))
    geometry = getattr(row, "geometry_simplified", None)
    coordinates = _line_coordinates(geometry, [])
    points = []
    if not coordinates or not stored:
        points = _gpx_points(getattr(row, "gpx_storage_key", None))
        if not coordinates:
            coordinates = _line_coordinates(geometry, points)
    if stored:
        return stored, stored_gain, stored_loss, coordinates, False
    samples, gain, loss = _profile_from_points(points)
    return samples, gain, loss, coordinates, True


def _paint_or_match(
    samples: list[dict],
    cached: Optional[dict],
    stored_mix: Optional[list],
    coordinates: list[list[float]],
) -> tuple[list[dict], list, Optional[dict]]:
    if _has_known_surface(samples):
        mix = stored_mix if stored_mix else surface_mix_from_samples(samples)
        return samples, mix, None
    return _with_surface(samples, cached, coordinates)


def _commit_track_cache(
    db: Session,
    row,
    *,
    painted: list[dict],
    mix: list,
    loss: Optional[float],
    fresh_cache: Optional[dict],
    profile_missing: bool,
) -> None:
    dirty = False
    stored = _stored_list(getattr(row, "elevation_profile", None))
    if painted and (profile_missing or (not _has_known_surface(stored or []) and _has_known_surface(painted))):
        row.elevation_profile = painted
        dirty = True
    if getattr(row, "elevation_loss_m", None) is None and loss is not None:
        row.elevation_loss_m = loss
        dirty = True
    if fresh_cache is not None:
        row.surface_profile = fresh_cache
        dirty = True
    stored_mix = getattr(row, "surface_mix", None)
    if mix and (not isinstance(stored_mix, list) or not stored_mix):
        row.surface_mix = mix
        dirty = True
    if dirty:
        db.commit()


def _with_surface(
    samples: list[dict],
    cached: Optional[dict],
    coordinates: list[list[float]],
) -> tuple[list[dict], list, Optional[dict]]:
    spans = cached.get("spans") if isinstance(cached, dict) else None
    if isinstance(spans, list) and spans:
        painted, mix = paint_profile(samples, cached)
        return painted, mix, None
    matched = match_surface(coordinates)
    if matched is None:
        painted, mix = paint_profile(samples, None)
        return painted, mix, None
    painted, mix = paint_profile(samples, matched)
    return painted, mix, matched


def _remember_elapsed(db: Session, row) -> Optional[int]:
    stored = getattr(row, "elapsed_s", None)
    if stored is not None and int(stored) > 0:
        return int(stored)
    span = elapsed_span_s(_gpx_points(getattr(row, "gpx_storage_key", None)))
    if span is None:
        return None
    row.elapsed_s = span
    db.commit()
    return span


def _gpx_points(key: Optional[str]):
    if not key:
        return []
    data = get_gpx_storage().get(key)
    if not data:
        return []
    try:
        return parse_gpx_bytes(data).points
    except ValueError:
        return []


def _line_coordinates(geometry, points) -> list[list[float]]:
    if isinstance(geometry, dict):
        coords = geometry.get("coordinates")
        if isinstance(coords, list) and len(coords) >= 2:
            return [[float(item[0]), float(item[1])] for item in coords if isinstance(item, (list, tuple)) and len(item) >= 2]
    if len(points) >= 2:
        return [[point.lng, point.lat] for point in points]
    return []


def _resolve_sensors(row, points_hint) -> tuple[list, list, list]:
    stored_hr = getattr(row, "hr_profile", None)
    stored_power = getattr(row, "power_profile", None)
    stored_speed = getattr(row, "speed_profile", None)
    hr_ready = isinstance(stored_hr, list)
    power_ready = isinstance(stored_power, list)
    speed_ready = isinstance(stored_speed, list) and speed_profile_is_current(stored_speed)
    if hr_ready and power_ready and speed_ready:
        return stored_hr, stored_power, stored_speed
    points = points_hint if points_hint is not None else _gpx_points(getattr(row, "gpx_storage_key", None))
    hr = stored_hr if hr_ready else hr_profile_from_points(
        points, distance_m=getattr(row, "distance_m", None)
    )
    power = stored_power if power_ready else power_profile_from_points(
        points, distance_m=getattr(row, "distance_m", None)
    )
    if speed_ready:
        speed = stored_speed
    elif points:
        speed = speed_profile_from_points(points)
    else:
        speed = stored_speed if isinstance(stored_speed, list) else []
    return hr, power, speed


def _commit_sensor_cache(db: Session, row, hr_profile, power_profile, speed_profile) -> None:
    dirty = False
    if has_series(hr_profile) and not has_series(getattr(row, "hr_profile", None)):
        row.hr_profile = hr_profile
        dirty = True
    if has_series(power_profile) and not has_series(getattr(row, "power_profile", None)):
        row.power_profile = power_profile
        dirty = True
    if has_series(speed_profile) and (
        not has_series(getattr(row, "speed_profile", None))
        or not speed_profile_is_current(getattr(row, "speed_profile", None))
    ):
        row.speed_profile = speed_profile
        dirty = True
    if dirty:
        db.commit()


def _profile_from_points(points) -> tuple[list[dict], Optional[float], Optional[float]]:
    elevated = [point for point in points if point.ele is not None]
    if len(elevated) < 2:
        return [], None, None
    samples: list[dict] = []
    distance = 0.0
    previous = None
    for point in points:
        if previous is not None and previous.has_gps and point.has_gps:
            distance += haversine_m(previous.lat, previous.lng, point.lat, point.lng)
        if point.ele is None:
            previous = point
            continue
        samples.append(
            {
                "d_m": round(distance, 1),
                "ele_m": round(float(point.ele), 1),
                "surface": "unknown",
            }
        )
        previous = point
    samples = downsample_elevation_profile(samples)
    elevations = [float(point.ele) for point in points if point.ele is not None]
    gain, loss = elevation_gain_loss(elevations)
    return samples, gain, loss


def _has_known_surface(samples: list) -> bool:
    return any(
        isinstance(sample, dict) and sample.get("surface") not in (None, "", "unknown")
        for sample in samples
    )


def _stored_list(value) -> Optional[list]:
    return value if isinstance(value, list) and value else None


def _endpoints(coordinates: list[list[float]]) -> list[list[float]]:
    if len(coordinates) < 2:
        return []
    return [coordinates[0], coordinates[-1]]


def _payload(**fields) -> dict:
    profile = fields.get("elevation_profile") or []
    mix = fields.get("surface_mix") or []
    if profile and not mix:
        fields["surface_mix"] = surface_mix_from_samples(profile)
    return fields
