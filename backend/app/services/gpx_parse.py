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


MAP_POINT_CAP = 800
RDP_TOLERANCE_M = 10.0


def simplify_points(
    points: list[TrackPoint],
    max_points: int = MAP_POINT_CAP,
    tolerance_m: float = RDP_TOLERANCE_M,
) -> list[TrackPoint]:
    if len(points) <= 2:
        return points
    coords = [(p.lng, p.lat) for p in points]
    simplified = _rdp(coords, tolerance_m)
    while len(simplified) > max_points and tolerance_m < 2000:
        tolerance_m *= 1.6
        simplified = _rdp(coords, tolerance_m)
    if len(simplified) > max_points:
        step = max(1, (len(simplified) - 1) // (max_points - 1))
        reduced = simplified[::step]
        if reduced[-1] != coords[-1]:
            reduced.append(coords[-1])
        if len(reduced) > max_points:
            reduced = reduced[: max_points - 1] + [coords[-1]]
        simplified = reduced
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


def _rdp(points: list[tuple[float, float]], epsilon_m: float) -> list[tuple[float, float]]:
    if len(points) < 3:
        return points
    keep = [False] * len(points)
    keep[0] = True
    keep[-1] = True
    stack = [(0, len(points) - 1)]
    while stack:
        start_i, end_i = stack.pop()
        start, end = points[start_i], points[end_i]
        max_dist = 0.0
        index = start_i
        for i in range(start_i + 1, end_i):
            dist = _perp_dist_m(points[i], start, end)
            if dist > max_dist:
                index = i
                max_dist = dist
        if max_dist > epsilon_m:
            keep[index] = True
            stack.append((start_i, index))
            stack.append((index, end_i))
    return [pt for pt, kept in zip(points, keep) if kept]


def _perp_dist_m(point, start, end) -> float:
    lng, lat = point
    lng1, lat1 = start
    lng2, lat2 = end
    lat0 = math.radians((lat1 + lat2) / 2.0)
    m_per_deg_lat = 111320.0
    m_per_deg_lng = 111320.0 * max(0.01, math.cos(lat0))

    def xy(ln: float, lt: float) -> tuple[float, float]:
        return (ln - lng1) * m_per_deg_lng, (lt - lat1) * m_per_deg_lat

    px, py = xy(lng, lat)
    bx, by = xy(lng2, lat2)
    if bx == 0 and by == 0:
        return math.hypot(px, py)
    t = (px * bx + py * by) / (bx * bx + by * by)
    t = max(0.0, min(1.0, t))
    return math.hypot(px - t * bx, py - t * by)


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
