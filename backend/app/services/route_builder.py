from __future__ import annotations

from dataclasses import dataclass
from typing import Optional

import httpx

from app.core.config import settings
from app.services.gpx_parse import haversine_m
from app.services.surface import (
    apply_surface_spans,
    group_surface,
    surface_mix_from_samples,
    surface_spans,
    surfaces_for_points,
)


GRAPHHOPPER_URL = "https://graphhopper.com/api/1/route"
GRAPHHOPPER_MATCH_URL = "https://graphhopper.com/api/1/match"
MAX_WAYPOINTS = 20
MATCH_POINT_CAP = 120


class RouteBuilderConfigError(Exception):
    """GraphHopper is not configured."""


class RouteBuilderUpstreamError(Exception):
    """GraphHopper rejected the request or returned no path."""


PROFILE_POINT_CAP = 1200


def downsample_elevation_profile(
    samples: list[dict], cap: int = PROFILE_POINT_CAP
) -> list[dict]:
    """Keep first/last plus min and max in each bucket so peaks stay visible."""
    if len(samples) <= cap:
        return samples
    if cap < 3:
        return [samples[0], samples[-1]]
    out = [samples[0]]
    inner_count = len(samples) - 2
    buckets = max(1, (cap - 2) // 2)
    for bucket in range(buckets):
        start = 1 + int(bucket * inner_count / buckets)
        end = 1 + int((bucket + 1) * inner_count / buckets)
        if start >= end or start >= len(samples) - 1:
            continue
        min_i = max_i = start
        for index in range(start, min(end, len(samples) - 1)):
            elevation = samples[index]["ele_m"]
            if elevation < samples[min_i]["ele_m"]:
                min_i = index
            if elevation > samples[max_i]["ele_m"]:
                max_i = index
        first, second = (min_i, max_i) if min_i <= max_i else (max_i, min_i)
        if len(out) < cap - 1:
            out.append(samples[first])
        if first != second and len(out) < cap - 1:
            out.append(samples[second])
    out.append(samples[-1])
    return out


@dataclass(frozen=True)
class RoutePreview:
    coordinates: list[list[float]]
    distance_m: float
    elevation_m: float
    elevation_loss_m: float
    duration_s: int
    elevations: Optional[list[float]]
    elevation_profile: list[dict]
    surface_mix: list[dict]


def _clamp01(value: float) -> float:
    return max(0.0, min(1.0, value))


def _upstream_message(response: httpx.Response) -> str:
    try:
        data = response.json()
    except ValueError:
        data = None
    if isinstance(data, dict):
        message = data.get("message")
        if isinstance(message, str) and message.strip():
            return message.strip()[:400]
    text = (getattr(response, "text", None) or "").strip()
    return text[:400] if text else f"HTTP {response.status_code}"


def _flexible_mode_forbidden(response: httpx.Response) -> bool:
    if response.status_code < 400:
        return False
    return "flexible" in _upstream_message(response).lower()


def _points_gpx(points: list[list[float]]) -> str:
    track = []
    for point in points:
        if len(point) < 2:
            continue
        track.append(f'<trkpt lat="{point[1]}" lon="{point[0]}"></trkpt>')
    body = "".join(track)
    return (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<gpx version="1.1" creator="cycle-travels">'
        f"<trk><trkseg>{body}</trkseg></trk></gpx>"
    )


def _route_payload(
    points: list[list[float]],
    *,
    surface: Optional[float],
    directness: Optional[float],
    elevation: Optional[float],
    flexible: bool,
) -> dict:
    payload: dict = {
        "points": points,
        "profile": "bike",
        "elevation": True,
        "instructions": False,
        "points_encoded": False,
        "details": ["surface"],
    }
    if not flexible:
        return payload
    custom_model = build_custom_model(surface, directness, elevation)
    if custom_model is None:
        return payload
    payload["custom_model"] = custom_model
    # Custom models need flexible mode; GraphHopper free packages reject this.
    payload["ch.disable"] = True
    return payload


def _factor(value: float) -> str:
    return f"{value:.2f}"


def build_custom_model(
    surface: Optional[float],
    directness: Optional[float],
    elevation: Optional[float],
) -> Optional[dict]:
    """Map nullable 0..1 sliders onto a GraphHopper custom model.

    ``None`` omits that dimension. All-null returns ``None`` (use the stock
    bike profile, no ``ch.disable``).
    """
    priority: list[dict] = []
    distance_influence: Optional[float] = None

    if surface is not None:
        strength = _clamp01(surface)
        if strength < 0.5:
            unpaved = strength / 0.5
            if unpaved < 0.99:
                priority.append(
                    {
                        "if": "surface == GRAVEL || surface == DIRT || surface == SAND",
                        "multiply_by": _factor(unpaved),
                    }
                )
                if unpaved < 0.2:
                    priority.append(
                        {
                            "if": "road_class == TRACK",
                            "multiply_by": _factor(unpaved),
                        }
                    )
        elif strength > 0.5:
            unpaved_pref = (strength - 0.5) / 0.5
            priority.append(
                {
                    "if": "surface == GRAVEL || surface == DIRT || road_class == TRACK",
                    "multiply_by": _factor(1.0 + 0.6 * unpaved_pref),
                }
            )
            paved = 1.0 - 0.25 * unpaved_pref
            if paved < 0.99:
                priority.append(
                    {
                        "if": "surface == PAVED",
                        "multiply_by": _factor(paved),
                    }
                )

    if directness is not None:
        scenic = _clamp01(directness)
        distance_influence = round(150.0 * (1.0 - scenic), 1)
        if scenic > 0.05:
            priority.append(
                {
                    "if": "bike_network != MISSING",
                    "multiply_by": _factor(1.0 + 0.5 * scenic),
                }
            )
            priority.append(
                {
                    "if": "road_class == CYCLEWAY",
                    "multiply_by": _factor(1.0 + 0.35 * scenic),
                }
            )

    if elevation is not None:
        hills = _clamp01(elevation)
        if hills < 0.99:
            slope = 0.25 + 0.75 * hills
            priority.append(
                {
                    "if": "average_slope > 4",
                    "multiply_by": _factor(slope),
                }
            )
            priority.append(
                {
                    "if": "average_slope > 8",
                    "multiply_by": _factor(max(0.10, slope * 0.6)),
                }
            )

    if not priority and distance_influence is None:
        return None

    model: dict = {}
    if priority:
        model["priority"] = priority
    if distance_influence is not None:
        model["distance_influence"] = distance_influence
    return model


def _extract_coordinates(path: dict) -> tuple[list[list[float]], Optional[list[float]]]:
    points = path.get("points")
    coords = points.get("coordinates") if isinstance(points, dict) else None
    if not isinstance(coords, list):
        return [], None
    out: list[list[float]] = []
    elevations: list[float] = []
    has_ele = True
    for raw in coords:
        if not isinstance(raw, (list, tuple)) or len(raw) < 2:
            continue
        out.append([float(raw[0]), float(raw[1])])
        if has_ele and len(raw) > 2 and raw[2] is not None:
            elevations.append(float(raw[2]))
        else:
            has_ele = False
    if not has_ele or len(elevations) != len(out):
        return out, None
    return out, elevations


def _elevation_profile(
    coordinates: list[list[float]],
    elevations: Optional[list[float]],
    surfaces: Optional[list[str]] = None,
) -> list[dict]:
    if not elevations or len(elevations) != len(coordinates):
        return []
    samples: list[dict] = []
    dist = 0.0
    prev: Optional[list[float]] = None
    for index, (point, ele) in enumerate(zip(coordinates, elevations)):
        if prev is not None:
            dist += haversine_m(prev[1], prev[0], point[1], point[0])
        label = "unknown"
        if surfaces is not None and index < len(surfaces):
            label = group_surface(surfaces[index])
        samples.append(
            {
                "d_m": round(dist, 1),
                "ele_m": round(float(ele), 1),
                "surface": label,
            }
        )
        prev = point
    return downsample_elevation_profile(samples)


def elevation_gain_loss(elevations: list[float]) -> tuple[float, float]:
    gain = 0.0
    loss = 0.0
    previous: Optional[float] = None
    for value in elevations:
        if previous is not None:
            delta = value - previous
            if delta > 0:
                gain += delta
            elif delta < 0:
                loss -= delta
        previous = value
    return gain, loss


def preview_route(
    points: list[list[float]],
    *,
    surface: Optional[float] = None,
    directness: Optional[float] = None,
    elevation: Optional[float] = None,
    client: Optional[httpx.Client] = None,
) -> RoutePreview:
    key = settings.GRAPHHOPPER_API_KEY
    if not key:
        raise RouteBuilderConfigError("Route builder is not configured")
    if len(points) < 2:
        raise ValueError("Need at least two points")
    if len(points) > MAX_WAYPOINTS:
        raise ValueError(f"At most {MAX_WAYPOINTS} waypoints")

    payload = _route_payload(
        points,
        surface=surface,
        directness=directness,
        elevation=elevation,
        flexible=True,
    )

    owns_client = client is None
    http = client or httpx.Client(timeout=30)
    try:
        try:
            response = http.post(
                GRAPHHOPPER_URL,
                params={"key": key},
                json=payload,
            )
            if _flexible_mode_forbidden(response):
                response = http.post(
                    GRAPHHOPPER_URL,
                    params={"key": key},
                    json=_route_payload(
                        points,
                        surface=surface,
                        directness=directness,
                        elevation=elevation,
                        flexible=False,
                    ),
                )
        except httpx.HTTPError as exc:
            raise RouteBuilderUpstreamError(
                "Could not reach the routing service"
            ) from exc
    finally:
        if owns_client:
            http.close()

    if response.status_code >= 400:
        raise RouteBuilderUpstreamError(_upstream_message(response))

    try:
        data = response.json()
    except ValueError as exc:
        raise RouteBuilderUpstreamError("Routing service returned invalid JSON") from exc

    paths = data.get("paths") if isinstance(data, dict) else None
    if not paths:
        raise RouteBuilderUpstreamError("No route found")
    path = paths[0]
    coordinates, elevations = _extract_coordinates(path)
    if len(coordinates) < 2:
        raise RouteBuilderUpstreamError("No route found")
    time_ms = path.get("time") or 0
    try:
        duration_s = max(0, int(round(float(time_ms) / 1000.0)))
    except (TypeError, ValueError):
        duration_s = 0
    try:
        loss = float(path.get("descend") or 0)
    except (TypeError, ValueError):
        loss = 0.0
    surfaces = surfaces_for_points(path, len(coordinates))
    profile = _elevation_profile(coordinates, elevations, surfaces)
    return RoutePreview(
        coordinates=coordinates,
        distance_m=float(path.get("distance") or 0),
        elevation_m=float(path.get("ascend") or 0),
        elevation_loss_m=loss,
        duration_s=duration_s,
        elevations=elevations,
        elevation_profile=profile,
        surface_mix=surface_mix_from_samples(profile),
    )


def match_surface(
    points: list[list[float]],
    *,
    client: Optional[httpx.Client] = None,
) -> Optional[dict]:
    """Map-match a trace and return ``{mix, spans}``. ``None`` when unavailable."""
    key = settings.GRAPHHOPPER_API_KEY
    if not key or len(points) < 2:
        return None
    trimmed = _cap_points(points, MATCH_POINT_CAP)
    owns_client = client is None
    http = client or httpx.Client(timeout=30)
    try:
        response = http.post(
            GRAPHHOPPER_MATCH_URL,
            params={
                "key": key,
                "vehicle": "bike",
                "profile": "bike",
                "type": "json",
                "points_encoded": "false",
                "instructions": "false",
                "elevation": "true",
                "details": "surface",
            },
            content=_points_gpx(trimmed),
            headers={"Content-Type": "application/gpx+xml"},
        )
    except httpx.HTTPError:
        return None
    finally:
        if owns_client:
            http.close()
    if response.status_code >= 400:
        return None
    try:
        data = response.json()
    except ValueError:
        return None
    paths = data.get("paths") if isinstance(data, dict) else None
    if not paths:
        return None
    path = paths[0]
    coordinates, elevations = _extract_coordinates(path)
    if len(coordinates) < 2:
        return None
    surfaces = surfaces_for_points(path, len(coordinates))
    profile = _elevation_profile(coordinates, elevations, surfaces)
    if not profile:
        profile = _profile_without_elevation(coordinates, surfaces)
    return {
        "mix": surface_mix_from_samples(profile),
        "spans": surface_spans(profile),
    }


def paint_profile(samples: list[dict], cached: Optional[dict]) -> tuple[list[dict], list[dict]]:
    """Apply a cached or empty surface profile onto elevation samples."""
    if not samples:
        mix = []
        if isinstance(cached, dict) and isinstance(cached.get("mix"), list):
            mix = cached["mix"]
        return samples, mix
    spans = cached.get("spans") if isinstance(cached, dict) else None
    if isinstance(spans, list) and spans:
        painted = apply_surface_spans(samples, spans)
        mix = cached.get("mix") if isinstance(cached, dict) else None
        if not isinstance(mix, list) or not mix:
            mix = surface_mix_from_samples(painted)
        return painted, mix
    unknown = [{**sample, "surface": "unknown"} for sample in samples]
    return unknown, surface_mix_from_samples(unknown)


def _profile_without_elevation(
    coordinates: list[list[float]], surfaces: list[str]
) -> list[dict]:
    samples: list[dict] = []
    dist = 0.0
    prev: Optional[list[float]] = None
    for index, point in enumerate(coordinates):
        if prev is not None:
            dist += haversine_m(prev[1], prev[0], point[1], point[0])
        label = surfaces[index] if index < len(surfaces) else "unknown"
        samples.append({"d_m": round(dist, 1), "ele_m": 0.0, "surface": group_surface(label)})
        prev = point
    return samples


def _cap_points(points: list[list[float]], cap: int) -> list[list[float]]:
    if len(points) <= cap:
        return points
    last = cap - 1
    selected = []
    for index in range(cap):
        source = round(index * (len(points) - 1) / last)
        selected.append(points[source])
    return selected
