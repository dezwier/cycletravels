"""Read-only geometry, elevation, and surface for one ride or saved route."""

from __future__ import annotations

from typing import Optional
from uuid import UUID

from sqlalchemy.orm import Session

from app.models.profile import Profile
from app.models.user_activity import UserActivity
from app.services.gpx_parse import haversine_m, parse_gpx_bytes
from app.services.gpx_storage import get_gpx_storage
from app.services.route_builder import (
    elevation_gain_loss,
    match_surface,
    paint_profile,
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
    points = _gpx_points(row.gpx_storage_key)
    coordinates = _line_coordinates(row.geometry_simplified, points)
    profile_samples, gain, loss = _profile_from_points(points)
    if not profile_samples:
        return _payload(
            kind="ride",
            row_id=row.id,
            name=row.name or "Ride",
            distance_m=row.distance_m,
            duration_s=row.duration_s,
            elevation_m=row.elevation_m,
            elevation_loss_m=loss,
            coordinates=coordinates,
            waypoints=_endpoints(coordinates),
            elevation_profile=[],
            surface_mix=[],
            builder_prefs=None,
            min_lat=row.min_lat,
            max_lat=row.max_lat,
            min_lng=row.min_lng,
            max_lng=row.max_lng,
        )
    painted, mix, cached = _with_surface(
        profile_samples,
        row.surface_profile if isinstance(row.surface_profile, dict) else None,
        coordinates,
    )
    if cached is not None and cached is not row.surface_profile:
        row.surface_profile = cached
        db.commit()
    return _payload(
        kind="ride",
        row_id=row.id,
        name=row.name or "Ride",
        distance_m=row.distance_m,
        duration_s=row.duration_s,
        elevation_m=row.elevation_m if row.elevation_m is not None else gain,
        elevation_loss_m=loss,
        coordinates=coordinates,
        waypoints=_endpoints(coordinates),
        elevation_profile=painted,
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
    stored_profile = row.elevation_profile if isinstance(row.elevation_profile, list) else None
    points = _gpx_points(row.gpx_storage_key)
    coordinates = _line_coordinates(row.geometry_simplified, points)
    if stored_profile:
        profile_samples = stored_profile
        gain = row.elevation_gain_m if row.elevation_gain_m is not None else row.elevation
        loss = row.elevation_loss_m
    else:
        profile_samples, gain, loss = _profile_from_points(points)
        if gain is None:
            gain = row.elevation_gain_m if row.elevation_gain_m is not None else row.elevation
        if loss is None:
            loss = row.elevation_loss_m
    has_surface = any(
        isinstance(sample, dict) and sample.get("surface") not in (None, "", "unknown")
        for sample in profile_samples
    )
    cached = row.surface_profile if isinstance(row.surface_profile, dict) else None
    if has_surface:
        painted = profile_samples
        mix = row.surface_mix if isinstance(row.surface_mix, list) and row.surface_mix else surface_mix_from_samples(painted)
        fresh_cache = None
    else:
        painted, mix, fresh_cache = _with_surface(profile_samples, cached, coordinates)
    if fresh_cache is not None:
        row.surface_profile = fresh_cache
        row.surface_mix = mix
        db.commit()
    waypoints = row.waypoints if isinstance(row.waypoints, list) and len(row.waypoints) >= 2 else _endpoints(coordinates)
    return _payload(
        kind="route",
        row_id=row.id,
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
        surface_mix=mix,
        builder_prefs=row.builder_prefs if isinstance(row.builder_prefs, dict) else None,
        min_lat=row.min_lat,
        max_lat=row.max_lat,
        min_lng=row.min_lng,
        max_lng=row.max_lng,
    )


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


def _profile_from_points(points) -> tuple[list[dict], Optional[float], Optional[float]]:
    elevated = [point for point in points if point.ele is not None]
    if len(elevated) < 2:
        return [], None, None
    samples: list[dict] = []
    distance = 0.0
    previous = None
    for point in points:
        if previous is not None:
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
    if len(samples) > 240:
        last = len(samples) - 1
        step = last / 239
        reduced = [samples[round(index * step)] for index in range(239)]
        reduced.append(samples[-1])
        samples = reduced
    elevations = [float(point.ele) for point in points if point.ele is not None]
    gain, loss = elevation_gain_loss(elevations)
    return samples, gain, loss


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
