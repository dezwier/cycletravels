from __future__ import annotations

import hashlib
import math
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from io import BytesIO
from typing import Optional

import gpxpy
import gpxpy.gpx


@dataclass
class TrackPoint:
    lat: float
    lng: float
    ele: Optional[float] = None
    time: Optional[datetime] = None


@dataclass
class ParsedTrack:
    name: Optional[str]
    points: list[TrackPoint]
    started_at: Optional[datetime]
    duration_s: Optional[int]
    distance_m: float
    elevation_m: float
    start_lat: Optional[float]
    start_lng: Optional[float]
    min_lat: Optional[float]
    max_lat: Optional[float]
    min_lng: Optional[float]
    max_lng: Optional[float]


def haversine_m(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    r = 6371000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlmb = math.radians(lng2 - lng1)
    a = math.sin(dphi / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dlmb / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def parse_gpx_bytes(data: bytes) -> ParsedTrack:
    gpx = gpxpy.parse(BytesIO(data))
    points: list[TrackPoint] = []
    name = None
    for track in gpx.tracks:
        name = name or track.name
        for segment in track.segments:
            for p in segment.points:
                points.append(
                    TrackPoint(
                        lat=p.latitude,
                        lng=p.longitude,
                        ele=p.elevation,
                        time=p.time,
                    )
                )
    if not points:
        for route in gpx.routes:
            name = name or route.name
            for p in route.points:
                points.append(
                    TrackPoint(
                        lat=p.latitude,
                        lng=p.longitude,
                        ele=p.elevation,
                        time=p.time,
                    )
                )
    if not points:
        raise ValueError("GPX file contains no track points")
    return build_parsed_track(points, name=name)


def build_parsed_track(points: list[TrackPoint], name: Optional[str] = None) -> ParsedTrack:
    if not points:
        raise ValueError("Track has no points")
    distance = 0.0
    elevation = 0.0
    for prev, curr in zip(points, points[1:]):
        distance += haversine_m(prev.lat, prev.lng, curr.lat, curr.lng)
        if prev.ele is not None and curr.ele is not None and curr.ele > prev.ele:
            elevation += curr.ele - prev.ele
    times = [p.time for p in points if p.time is not None]
    started_at = times[0] if times else None
    duration_s = None
    if len(times) >= 2:
        duration_s = max(0, int((times[-1] - times[0]).total_seconds()))
    lats = [p.lat for p in points]
    lngs = [p.lng for p in points]
    return ParsedTrack(
        name=name,
        points=points,
        started_at=_as_naive_utc(started_at),
        duration_s=duration_s,
        distance_m=distance,
        elevation_m=elevation,
        start_lat=points[0].lat,
        start_lng=points[0].lng,
        min_lat=min(lats),
        max_lat=max(lats),
        min_lng=min(lngs),
        max_lng=max(lngs),
    )


def _as_naive_utc(value: Optional[datetime]) -> Optional[datetime]:
    if value is None:
        return None
    if value.tzinfo is not None:
        return value.astimezone(timezone.utc).replace(tzinfo=None)
    return value


def content_hash(points: list[TrackPoint]) -> str:
    parts = [f"{round(p.lat, 5):.5f},{round(p.lng, 5):.5f}" for p in points[:: max(1, len(points) // 500)]]
    payload = "|".join(parts).encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


def simplify_points(points: list[TrackPoint], max_points: int = 200) -> list[TrackPoint]:
    if len(points) <= max_points:
        return points
    coords = [(p.lng, p.lat) for p in points]
    # Approximate tolerance in degrees so the result is around max_points.
    tolerance = 0.0002
    simplified = _rdp(coords, tolerance)
    while len(simplified) > max_points and tolerance < 0.05:
        tolerance *= 1.6
        simplified = _rdp(coords, tolerance)
    if len(simplified) > max_points:
        step = max(1, len(simplified) // max_points)
        simplified = simplified[::step][:max_points]
    lookup = {(round(p.lng, 6), round(p.lat, 6)): p for p in points}
    out: list[TrackPoint] = []
    for lng, lat in simplified:
        out.append(lookup.get((round(lng, 6), round(lat, 6)), TrackPoint(lat=lat, lng=lng)))
    return out


def geometry_geojson(points: list[TrackPoint]) -> dict:
    simplified = simplify_points(points)
    return {
        "type": "LineString",
        "coordinates": [[round(p.lng, 6), round(p.lat, 6)] for p in simplified],
    }


def downsample_geojson(geometry: dict, zoom: float) -> dict:
    coords = geometry.get("coordinates") or []
    if zoom >= 12 or len(coords) <= 40:
        return geometry
    target = 40 if zoom < 8 else 80
    if len(coords) <= target:
        return geometry
    step = max(1, len(coords) // target)
    reduced = coords[::step]
    if reduced[-1] != coords[-1]:
        reduced.append(coords[-1])
    return {"type": "LineString", "coordinates": reduced}


def gpx_from_streams(
    *,
    name: str,
    latlng: list[list[float]],
    altitude: Optional[list[float]] = None,
    times: Optional[list[int]] = None,
    started_at: Optional[datetime] = None,
) -> bytes:
    gpx = gpxpy.gpx.GPX()
    gpx.creator = "CycleTravels"
    track = gpxpy.gpx.GPXTrack(name=name)
    gpx.tracks.append(track)
    segment = gpxpy.gpx.GPXTrackSegment()
    track.segments.append(segment)
    start = started_at or datetime.now(timezone.utc)
    if start.tzinfo is None:
        start = start.replace(tzinfo=timezone.utc)
    for i, pair in enumerate(latlng):
        if not pair or len(pair) < 2:
            continue
        lat, lng = float(pair[0]), float(pair[1])
        ele = None
        if altitude and i < len(altitude) and altitude[i] is not None:
            ele = float(altitude[i])
        t = None
        if times and i < len(times) and times[i] is not None:
            t = start + timedelta(seconds=int(times[i]))
        segment.points.append(
            gpxpy.gpx.GPXTrackPoint(latitude=lat, longitude=lng, elevation=ele, time=t)
        )
    xml = gpx.to_xml()
    return xml.encode("utf-8")


def _rdp(points: list[tuple[float, float]], epsilon: float) -> list[tuple[float, float]]:
    if len(points) < 3:
        return points
    start, end = points[0], points[-1]
    max_dist = 0.0
    index = 0
    for i in range(1, len(points) - 1):
        dist = _perp_dist(points[i], start, end)
        if dist > max_dist:
            index = i
            max_dist = dist
    if max_dist > epsilon:
        left = _rdp(points[: index + 1], epsilon)
        right = _rdp(points[index:], epsilon)
        return left[:-1] + right
    return [start, end]


def _perp_dist(point, start, end) -> float:
    (x, y), (x1, y1), (x2, y2) = point, start, end
    dx, dy = x2 - x1, y2 - y1
    if dx == 0 and dy == 0:
        return math.hypot(x - x1, y - y1)
    t = ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)
    t = max(0.0, min(1.0, t))
    return math.hypot(x - (x1 + t * dx), y - (y1 + t * dy))


def extract_gpx_files_from_zip(data: bytes) -> list[tuple[str, bytes]]:
    import zipfile

    out: list[tuple[str, bytes]] = []
    with zipfile.ZipFile(BytesIO(data)) as zf:
        for info in zf.infolist():
            if info.is_dir():
                continue
            if not info.filename.lower().endswith(".gpx"):
                continue
            out.append((info.filename, zf.read(info)))
    if not out:
        raise ValueError("ZIP archive contains no GPX files")
    return out
