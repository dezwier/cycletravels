from __future__ import annotations

import hashlib
import math
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from io import BytesIO
from typing import Optional

import gpxpy
import gpxpy.gpx


GPXTPX_NS = "http://www.garmin.com/xmlschemas/TrackPointExtension/v1"


@dataclass
class TrackPoint:
    lat: Optional[float] = None
    lng: Optional[float] = None
    ele: Optional[float] = None
    time: Optional[datetime] = None
    hr: Optional[float] = None
    power: Optional[float] = None
    speed: Optional[float] = None

    @property
    def has_gps(self) -> bool:
        return self.lat is not None and self.lng is not None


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
    elapsed_s: Optional[int] = None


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
                hr, power, speed = extension_sensors(p)
                points.append(
                    TrackPoint(
                        lat=p.latitude,
                        lng=p.longitude,
                        ele=p.elevation,
                        time=p.time,
                        hr=hr,
                        power=power,
                        speed=speed,
                    )
                )
    if not points:
        for route in gpx.routes:
            name = name or route.name
            for p in route.points:
                hr, power, speed = extension_sensors(p)
                points.append(
                    TrackPoint(
                        lat=p.latitude,
                        lng=p.longitude,
                        ele=p.elevation,
                        time=p.time,
                        hr=hr,
                        power=power,
                        speed=speed,
                    )
                )
    if not points:
        raise ValueError("GPX file contains no track points")
    return build_parsed_track(points, name=name)


def elapsed_span_s(points) -> Optional[int]:
    """Wall-clock seconds from the first timestamp to the last, pauses included."""
    times = [point.time for point in points if getattr(point, "time", None) is not None]
    if len(times) < 2:
        return None
    span = int((times[-1] - times[0]).total_seconds())
    return span if span > 0 else None


def wall_clock_seconds(*values: Optional[int]) -> Optional[int]:
    best: Optional[int] = None
    for value in values:
        if value is None:
            continue
        seconds = int(value)
        if seconds <= 0:
            continue
        if best is None or seconds > best:
            best = seconds
    return best


def build_parsed_track(points: list[TrackPoint], name: Optional[str] = None) -> ParsedTrack:
    if not points:
        raise ValueError("Track has no points")
    distance = 0.0
    elevation = 0.0
    gps = [p for p in points if p.has_gps]
    for prev, curr in zip(gps, gps[1:]):
        distance += haversine_m(prev.lat, prev.lng, curr.lat, curr.lng)
        if prev.ele is not None and curr.ele is not None and curr.ele > prev.ele:
            elevation += curr.ele - prev.ele
    times = [p.time for p in points if p.time is not None]
    started_at = times[0] if times else None
    duration_s = elapsed_span_s(points)
    lats = [p.lat for p in gps if p.lat is not None]
    lngs = [p.lng for p in gps if p.lng is not None]
    start = gps[0] if gps else None
    return ParsedTrack(
        name=name,
        points=points,
        started_at=_as_naive_utc(started_at),
        duration_s=duration_s,
        elapsed_s=duration_s,
        distance_m=distance,
        elevation_m=elevation,
        start_lat=start.lat if start else None,
        start_lng=start.lng if start else None,
        min_lat=min(lats) if lats else None,
        max_lat=max(lats) if lats else None,
        min_lng=min(lngs) if lngs else None,
        max_lng=max(lngs) if lngs else None,
    )


def _as_naive_utc(value: Optional[datetime]) -> Optional[datetime]:
    if value is None:
        return None
    if value.tzinfo is not None:
        return value.astimezone(timezone.utc).replace(tzinfo=None)
    return value


def content_hash(points: list[TrackPoint]) -> str:
    gps = [p for p in points if p.has_gps]
    if len(gps) < 2:
        return ""
    parts = [
        f"{round(p.lat, 5):.5f},{round(p.lng, 5):.5f}"
        for p in gps[:: max(1, len(gps) // 500)]
    ]
    payload = "|".join(parts).encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


MAP_POINT_CAP = 2000
RDP_TOLERANCE_M = 8.0
RDP_TOLERANCE_MAX_M = 40.0


def simplify_points(
    points: list[TrackPoint],
    max_points: int = MAP_POINT_CAP,
    tolerance_m: float = RDP_TOLERANCE_M,
) -> list[TrackPoint]:
    points = [p for p in points if p.has_gps]
    if len(points) <= 2:
        return points
    coords = [(p.lng, p.lat) for p in points]
    simplified = _rdp(coords, tolerance_m)
    while len(simplified) > max_points and tolerance_m < RDP_TOLERANCE_MAX_M:
        tolerance_m = min(tolerance_m * 1.6, RDP_TOLERANCE_MAX_M)
        simplified = _rdp(coords, tolerance_m)
        if tolerance_m >= RDP_TOLERANCE_MAX_M:
            break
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


def geometry_geojson(points: list[TrackPoint]) -> Optional[dict]:
    simplified = simplify_points(points)
    if len(simplified) < 2:
        return None
    return {
        "type": "LineString",
        "coordinates": [[round(p.lng, 6), round(p.lat, 6)] for p in simplified],
    }


def extension_sensors(point) -> tuple[Optional[float], Optional[float], Optional[float]]:
    hr = power = speed = None
    native_speed = getattr(point, "speed", None)
    if native_speed is not None:
        parsed = _as_float(str(native_speed))
        if parsed is not None:
            speed = parsed
    for ext in getattr(point, "extensions", None) or []:
        hr, power, speed = _scan_extension(ext, hr, power, speed)
    return hr, power, speed


def _scan_extension(
    el, hr: Optional[float], power: Optional[float], speed: Optional[float]
):
    tag = _local_name(getattr(el, "tag", ""))
    text = (getattr(el, "text", None) or "").strip()
    if text:
        if tag in {"hr", "heartrate", "heartratebpm"}:
            parsed = _as_float(text)
            if parsed is not None:
                hr = parsed
        elif tag in {"power", "watts"}:
            parsed = _as_float(text)
            if parsed is not None:
                power = parsed
        elif tag in {"speed", "velocity"}:
            parsed = _as_float(text)
            if parsed is not None:
                speed = parsed
    for child in list(el):
        hr, power, speed = _scan_extension(child, hr, power, speed)
    return hr, power, speed


def _local_name(tag: str) -> str:
    if not tag:
        return ""
    if "}" in tag:
        return tag.rsplit("}", 1)[-1].lower()
    if ":" in tag:
        return tag.rsplit(":", 1)[-1].lower()
    return tag.lower()


def _as_float(text: str) -> Optional[float]:
    try:
        return float(text)
    except (TypeError, ValueError):
        return None


def _sensor_extensions(
    hr: Optional[float],
    power: Optional[float],
    speed: Optional[float] = None,
) -> list:
    from xml.etree.ElementTree import Element

    nodes = []
    if hr is not None:
        hr_el = Element("hr")
        hr_el.text = str(int(round(float(hr))))
        nodes.append(hr_el)
    if power is not None:
        power_el = Element("power")
        power_el.text = str(int(round(float(power))))
        nodes.append(power_el)
    if speed is not None:
        speed_el = Element("speed")
        speed_el.text = f"{float(speed):.3f}"
        nodes.append(speed_el)
    return nodes


def gpx_from_streams(
    *,
    name: str,
    latlng: list[list[float]],
    altitude: Optional[list[float]] = None,
    times: Optional[list[int]] = None,
    started_at: Optional[datetime] = None,
    heartrate: Optional[list] = None,
    watts: Optional[list] = None,
    velocity: Optional[list] = None,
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
        point = gpxpy.gpx.GPXTrackPoint(latitude=lat, longitude=lng, elevation=ele, time=t)
        hr = None
        if heartrate and i < len(heartrate) and heartrate[i] is not None:
            hr = float(heartrate[i])
        watts_value = None
        if watts and i < len(watts) and watts[i] is not None:
            watts_value = float(watts[i])
        speed_ms = None
        if velocity and i < len(velocity) and velocity[i] is not None:
            speed_ms = float(velocity[i])
        for ext in _sensor_extensions(hr, watts_value, speed_ms):
            point.extensions.append(ext)
        segment.points.append(point)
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
