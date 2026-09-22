from __future__ import annotations

from typing import Optional
from uuid import UUID, uuid4

from sqlalchemy.orm import Session, joinedload

from app.models.profile import Profile
from app.models.route import Route
from app.models.route_profile import RouteProfile
from app.services.activity_list import isoformat_utc, preview_coordinates
from app.services.gpx_parse import TrackPoint, geometry_geojson, gpx_from_streams
from app.services.gpx_storage import get_gpx_storage
from app.services.surface import surface_profile_from_samples


def route_gpx_key(profile_id, route_id) -> str:
    return f"gpx/routes/{profile_id}/{route_id}.gpx"


def _track_payload(
    *,
    name: str,
    coordinates: list[list[float]],
    elevations: Optional[list[float]],
    distance_m: float,
    duration_s: Optional[int],
    elevation_m: Optional[float],
    elevation_loss_m: Optional[float],
    waypoints: Optional[list[list[float]]],
    builder_prefs: Optional[dict],
    elevation_profile: Optional[list],
    surface_mix: Optional[list],
) -> tuple[bytes, dict]:
    if len(coordinates) < 2:
        raise ValueError("Need at least two track points")
    latlng = [[float(point[1]), float(point[0])] for point in coordinates]
    altitude = None
    if elevations is not None and len(elevations) == len(coordinates):
        altitude = [float(value) for value in elevations]
    gpx_bytes = gpx_from_streams(name=name, latlng=latlng, altitude=altitude)
    points = [
        TrackPoint(
            lat=float(point[1]),
            lng=float(point[0]),
            ele=float(elevations[i]) if altitude is not None else None,
        )
        for i, point in enumerate(coordinates)
    ]
    geometry = geometry_geojson(points)
    lats = [point.lat for point in points]
    lngs = [point.lng for point in points]
    start = points[0]
    fields = {
        "title": name,
        "length": (distance_m / 1000.0) if distance_m else None,
        "elevation": elevation_m,
        "latitude": start.lat,
        "longitude": start.lng,
        "geometry_simplified": geometry,
        "distance_m": distance_m,
        "duration_s": duration_s,
        "elevation_gain_m": elevation_m,
        "elevation_loss_m": elevation_loss_m,
        "min_lat": min(lats),
        "max_lat": max(lats),
        "min_lng": min(lngs),
        "max_lng": max(lngs),
        "waypoints": waypoints,
        "builder_prefs": builder_prefs,
        "elevation_profile": elevation_profile,
        "surface_mix": surface_mix,
        "surface_profile": surface_profile_from_samples(elevation_profile, surface_mix),
    }
    return gpx_bytes, fields


def save_planned_route(
    db: Session,
    profile: Profile,
    *,
    title: str,
    coordinates: list[list[float]],
    elevations: Optional[list[float]] = None,
    distance_m: float = 0,
    duration_s: Optional[int] = None,
    elevation_m: Optional[float] = None,
    elevation_loss_m: Optional[float] = None,
    waypoints: Optional[list[list[float]]] = None,
    builder_prefs: Optional[dict] = None,
    elevation_profile: Optional[list] = None,
    surface_mix: Optional[list] = None,
) -> Route:
    route_id = uuid4()
    name = title.strip() or "Route"
    gpx_bytes, fields = _track_payload(
        name=name,
        coordinates=coordinates,
        elevations=elevations,
        distance_m=distance_m,
        duration_s=duration_s,
        elevation_m=elevation_m,
        elevation_loss_m=elevation_loss_m,
        waypoints=waypoints,
        builder_prefs=builder_prefs,
        elevation_profile=elevation_profile,
        surface_mix=surface_mix,
    )
    key = route_gpx_key(profile.id, route_id)
    get_gpx_storage().put(key, gpx_bytes)
    route = Route(id=route_id, gpx_storage_key=key, **fields)
    db.add(route)
    db.add(RouteProfile(route_id=route_id, profile_id=profile.id))
    db.commit()
    db.refresh(route)
    return route


def update_planned_route(
    db: Session,
    profile: Profile,
    route_id: UUID,
    *,
    title: str,
    coordinates: list[list[float]],
    elevations: Optional[list[float]] = None,
    distance_m: float = 0,
    duration_s: Optional[int] = None,
    elevation_m: Optional[float] = None,
    elevation_loss_m: Optional[float] = None,
    waypoints: Optional[list[list[float]]] = None,
    builder_prefs: Optional[dict] = None,
    elevation_profile: Optional[list] = None,
    surface_mix: Optional[list] = None,
) -> Optional[Route]:
    route = owned_gpx_route(db, profile.id, route_id)
    if route is None:
        return None
    name = title.strip() or route.title or "Route"
    gpx_bytes, fields = _track_payload(
        name=name,
        coordinates=coordinates,
        elevations=elevations,
        distance_m=distance_m,
        duration_s=duration_s,
        elevation_m=elevation_m,
        elevation_loss_m=elevation_loss_m,
        waypoints=waypoints,
        builder_prefs=builder_prefs,
        elevation_profile=elevation_profile,
        surface_mix=surface_mix,
    )
    key = route.gpx_storage_key or route_gpx_key(profile.id, route.id)
    get_gpx_storage().put(key, gpx_bytes)
    route.gpx_storage_key = key
    for field, value in fields.items():
        setattr(route, field, value)
    db.commit()
    db.refresh(route)
    return route


def owned_gpx_route(db: Session, profile_id: UUID, route_id: UUID) -> Optional[Route]:
    owned = db.query(RouteProfile.route_id).filter(
        RouteProfile.profile_id == profile_id,
        RouteProfile.route_id == route_id,
    )
    return (
        db.query(Route)
        .filter(Route.id.in_(owned), Route.gpx_storage_key.isnot(None))
        .one_or_none()
    )


def list_profile_gpx_routes(db: Session, profile_id: UUID) -> list[Route]:
    owned = db.query(RouteProfile.route_id).filter(RouteProfile.profile_id == profile_id)
    return (
        db.query(Route)
        .options(joinedload(Route.profiles).joinedload(RouteProfile.profile))
        .filter(
            Route.id.in_(owned),
            Route.gpx_storage_key.isnot(None),
        )
        .order_by(Route.time_updated.desc().nullslast(), Route.id.desc())
        .all()
    )


def route_to_list_item(row: Route) -> dict:
    gain = row.elevation_gain_m if row.elevation_gain_m is not None else row.elevation
    return {
        "id": str(row.id),
        "name": row.title,
        "provider": "route",
        "sport_type": "Route",
        "started_at": isoformat_utc(getattr(row, "time_updated", None)),
        "distance_m": row.distance_m if row.distance_m is not None else (
            (row.length or 0) * 1000 if row.length else None
        ),
        "duration_s": row.duration_s,
        "elevation_m": gain,
        "min_lat": row.min_lat,
        "max_lat": row.max_lat,
        "min_lng": row.min_lng,
        "max_lng": row.max_lng,
        "preview": preview_coordinates(row.geometry_simplified),
    }
