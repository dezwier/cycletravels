"""Distance-aligned heart-rate and power series, cached like elevation."""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from app.services.gpx_parse import TrackPoint, _as_naive_utc, haversine_m
from app.services.route_builder import PROFILE_POINT_CAP


FIELD_GPS = "gps"
FIELD_ELEVATION = "elevation"
FIELD_HR = "hr"
FIELD_POWER = "power"
FIELD_SPEED = "speed"

_MIN_SPEED_DT_S = 1.0
_MAX_SPEED_GAP_S = 90.0
_MAX_SPEED_KMH = 90.0
_SPEED_WINDOW_S = 5.0
_SPEED_PROFILE_VERSION = 2


def downsample_series(
    samples: list[dict],
    value_key: str,
    cap: int = PROFILE_POINT_CAP,
) -> list[dict]:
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
            value = samples[index][value_key]
            if value < samples[min_i][value_key]:
                min_i = index
            if value > samples[max_i][value_key]:
                max_i = index
        first, second = (min_i, max_i) if min_i <= max_i else (max_i, min_i)
        if len(out) < cap - 1:
            out.append(samples[first])
        if first != second and len(out) < cap - 1:
            out.append(samples[second])
    out.append(samples[-1])
    return out


def series_from_points(
    points: list[TrackPoint],
    attr: str,
    value_key: str,
    *,
    distance_m: Optional[float] = None,
) -> list[dict]:
    samples: list[dict] = []
    distance = 0.0
    previous = None
    gps = [p for p in points if p.has_gps]
    has_gps = len(gps) >= 2
    times = [p.time for p in points if p.time is not None]
    duration = (
        (times[-1] - times[0]).total_seconds() if len(times) >= 2 else 0.0
    )
    start = times[0] if times else None
    fallback_distance = distance_m if distance_m and distance_m > 0 else 0.0

    for point in points:
        value = getattr(point, attr, None)
        if previous is not None and has_gps and previous.has_gps and point.has_gps:
            distance += haversine_m(previous.lat, previous.lng, point.lat, point.lng)
        elif (
            previous is not None
            and not has_gps
            and start is not None
            and point.time is not None
            and duration > 0
            and fallback_distance > 0
        ):
            elapsed = (point.time - start).total_seconds()
            distance = max(0.0, min(fallback_distance, elapsed / duration * fallback_distance))
        if value is not None:
            sample = {
                "d_m": round(distance, 1),
                value_key: round(float(value), 1),
            }
            t_s = _elapsed_seconds(point.time, start)
            if t_s is not None:
                sample["t_s"] = t_s
            samples.append(sample)
        previous = point
    if len(samples) < 2:
        return []
    return downsample_series(samples, value_key)


def hr_profile_from_points(
    points: list[TrackPoint], *, distance_m: Optional[float] = None
) -> list[dict]:
    return series_from_points(points, "hr", "bpm", distance_m=distance_m)


def power_profile_from_points(
    points: list[TrackPoint], *, distance_m: Optional[float] = None
) -> list[dict]:
    return series_from_points(points, "power", "w", distance_m=distance_m)


def speed_profile_is_current(profile) -> bool:
    """True when the cached series was built with the windowed/device algorithm."""
    if not isinstance(profile, list):
        return False
    if len(profile) < 2:
        return True
    first = profile[0]
    return isinstance(first, dict) and first.get("v") == _SPEED_PROFILE_VERSION


def speed_profile_from_points(points: list[TrackPoint]) -> list[dict]:
    """Ride speed along the GPS distance axis.

    Prefer device/stream speed (m/s) when the file has it — Strava's
    velocity_smooth and Garmin Doppler readings are already filtered.
    Otherwise use distance over a ~5s window, not consecutive-point
    Δd/Δt, so 1Hz GPS jitter cannot draw 100 km/h spikes.
    """
    samples = _device_speed_samples(points)
    if len(samples) < 2:
        samples = _windowed_gps_speed_samples(points)
    return _finish_speed_profile(samples)


def _finish_speed_profile(samples: list[dict]) -> list[dict]:
    if len(samples) < 2:
        return []
    return stamp_speed_profile(downsample_series(samples, "kmh"))


def stamp_speed_profile(samples: list[dict]) -> list[dict]:
    if samples:
        samples[0]["v"] = _SPEED_PROFILE_VERSION
    return samples


def _speed_sample(distance: float, kmh: float, t_s: Optional[float]) -> dict:
    sample = {"d_m": round(distance, 1), "kmh": round(kmh, 1)}
    if t_s is not None:
        sample["t_s"] = t_s
    return sample


def _device_speed_samples(points: list[TrackPoint]) -> list[dict]:
    samples: list[dict] = []
    distance = 0.0
    previous = None
    times = [point.time for point in points if point.time is not None]
    start = times[0] if times else None
    for point in points:
        if previous is not None and previous.has_gps and point.has_gps:
            distance += haversine_m(previous.lat, previous.lng, point.lat, point.lng)
        speed_ms = getattr(point, "speed", None)
        previous = point
        if speed_ms is None:
            continue
        kmh = float(speed_ms) * 3.6
        if not 0 <= kmh <= _MAX_SPEED_KMH:
            continue
        samples.append(_speed_sample(distance, kmh, _elapsed_seconds(point.time, start)))
    return samples


def _windowed_gps_speed_samples(points: list[TrackPoint]) -> list[dict]:
    timed: list[tuple[float, float, Optional[float]]] = []
    distance = 0.0
    previous = None
    origin = None
    for point in points:
        if not point.has_gps or point.time is None:
            if point.has_gps:
                previous = point
            continue
        current = _as_naive_utc(point.time)
        if current is None:
            previous = point
            continue
        if previous is not None and previous.has_gps:
            distance += haversine_m(previous.lat, previous.lng, point.lat, point.lng)
        if origin is None:
            origin = current
        elapsed = (current - origin).total_seconds()
        timed.append((distance, elapsed, round(elapsed, 1)))
        previous = point
    if len(timed) < 2:
        return []

    samples: list[dict] = []
    for index in range(len(timed)):
        left = _speed_window_left(timed, index)
        dt = timed[index][1] - timed[left][1]
        if not (_MIN_SPEED_DT_S <= dt <= _MAX_SPEED_GAP_S):
            continue
        kmh = ((timed[index][0] - timed[left][0]) / dt) * 3.6
        if not 0 <= kmh <= _MAX_SPEED_KMH:
            continue
        samples.append(_speed_sample(timed[index][0], kmh, timed[index][2]))
    return samples


def _speed_window_left(timed: list[tuple[float, float, Optional[float]]], index: int) -> int:
    """Oldest point still inside the trailing window, without spanning a GPS gap."""
    elapsed = timed[index][1]
    left = index
    while left > 0 and elapsed - timed[left][1] < _SPEED_WINDOW_S:
        if elapsed - timed[left - 1][1] > _MAX_SPEED_GAP_S:
            break
        left -= 1
    return left


def incoming_fields(parsed, hr_profile, power_profile, speed_profile=None) -> list[str]:
    fields: list[str] = []
    if any(p.has_gps for p in parsed.points):
        fields.append(FIELD_GPS)
    if parsed.elevation_m or any(p.ele is not None for p in parsed.points):
        fields.append(FIELD_ELEVATION)
    if len(hr_profile) >= 2:
        fields.append(FIELD_HR)
    if len(power_profile) >= 2:
        fields.append(FIELD_POWER)
    if len(speed_profile or []) >= 2:
        fields.append(FIELD_SPEED)
    return fields


def contribution_payload(
    provider: str,
    external_id: str,
    fields: list[str],
    *,
    sensors_fetched: bool = True,
) -> dict:
    return {
        provider: {
            "external_id": external_id,
            "fields": sorted(set(fields)),
            "sensors_fetched": sensors_fetched,
        }
    }


def merge_contributions(existing, incoming: dict) -> dict:
    out = dict(existing or {})
    for provider, payload in incoming.items():
        prev = dict(out.get(provider) or {})
        fields = set(prev.get("fields") or []) | set(payload.get("fields") or [])
        prev.update(payload)
        prev["fields"] = sorted(fields)
        out[provider] = prev
    return out


def sensors_fetched(row, provider: str) -> bool:
    contrib = getattr(row, "source_contributions", None) or {}
    payload = contrib.get(provider) if isinstance(contrib, dict) else None
    return bool(isinstance(payload, dict) and payload.get("sensors_fetched"))


def has_series(value) -> bool:
    return isinstance(value, list) and len(value) >= 2


def point_distances(points: list[TrackPoint]) -> list[tuple[TrackPoint, float]]:
    out: list[tuple[TrackPoint, float]] = []
    distance = 0.0
    previous = None
    for point in points:
        if previous is not None and previous.has_gps and point.has_gps:
            distance += haversine_m(previous.lat, previous.lng, point.lat, point.lng)
        out.append((point, distance))
        previous = point
    return out


def align_samples_to_points(
    samples: list[tuple[Optional[datetime], float]],
    target_points: list[TrackPoint],
    value_key: str,
    *,
    distance_m: Optional[float] = None,
) -> list[dict]:
    """Map time-stamped values onto a GPS (or elapsed-time) distance axis."""
    if len(samples) < 2:
        return []
    lookup = _time_distance(target_points, distance_m=distance_m)
    if not lookup:
        fallback = distance_m if distance_m and distance_m > 0 else 0.0
        times = [t for t, _ in samples if t is not None]
        if len(times) < 2 or fallback <= 0:
            return []
        start, end = times[0], times[-1]
        duration = (end - start).total_seconds()
        if duration <= 0:
            return []
        aligned = []
        for time, value in samples:
            if time is None:
                continue
            elapsed = (time - start).total_seconds()
            aligned.append(
                {
                    "d_m": round(max(0.0, min(fallback, elapsed / duration * fallback)), 1),
                    value_key: round(float(value), 1),
                    "t_s": round(elapsed, 1),
                }
            )
        return downsample_series(aligned, value_key) if len(aligned) >= 2 else []

    aligned = []
    for time, value in samples:
        if time is None:
            continue
        distance, t_s = _lookup_distance(lookup, time)
        sample = {"d_m": round(distance, 1), value_key: round(float(value), 1)}
        if t_s is not None:
            sample["t_s"] = t_s
        aligned.append(sample)
    if len(aligned) < 2:
        return []
    return downsample_series(aligned, value_key)


def samples_from_points(points: list[TrackPoint], attr: str) -> list[tuple[Optional[datetime], float]]:
    out = []
    for point in points:
        value = getattr(point, attr, None)
        if value is None:
            continue
        out.append((_as_naive_utc(point.time) if point.time else None, float(value)))
    return out


def samples_from_profile(profile) -> list[tuple[Optional[datetime], float, str]]:
    """Return (time, value, key) unused — profiles store t_s not absolute time."""
    return []


def profile_values_with_elapsed(profile: list, value_key: str) -> list[tuple[Optional[float], float]]:
    out = []
    for sample in profile or []:
        if not isinstance(sample, dict) or sample.get(value_key) is None:
            continue
        out.append(
            (
                float(sample["t_s"]) if sample.get("t_s") is not None else None,
                float(sample[value_key]),
            )
        )
    return out


def realign_profile_to_points(
    profile: list,
    value_key: str,
    target_points: list[TrackPoint],
    *,
    started_at: Optional[datetime] = None,
    distance_m: Optional[float] = None,
) -> list[dict]:
    if not has_series(profile):
        return []
    start = _as_naive_utc(started_at)
    if start is None:
        times = [p.time for p in target_points if p.time is not None]
        start = _as_naive_utc(times[0]) if times else None
    samples: list[tuple[Optional[datetime], float]] = []
    for sample in profile:
        if not isinstance(sample, dict) or sample.get(value_key) is None:
            continue
        time = None
        if sample.get("t_s") is not None and start is not None:
            from datetime import timedelta

            time = start + timedelta(seconds=float(sample["t_s"]))
        samples.append((time, float(sample[value_key])))
    if all(time is None for time, _ in samples):
        return list(profile)
    return align_samples_to_points(samples, target_points, value_key, distance_m=distance_m)


def _elapsed_seconds(time, start) -> Optional[float]:
    if time is None or start is None:
        return None
    current = _as_naive_utc(time)
    origin = _as_naive_utc(start)
    if current is None or origin is None:
        return None
    return round((current - origin).total_seconds(), 1)


def _time_distance(
    points: list[TrackPoint], *, distance_m: Optional[float] = None
) -> list[tuple[datetime, float, float]]:
    start = None
    rows: list[tuple[datetime, float, float]] = []
    distance = 0.0
    previous = None
    gps = [p for p in points if p.has_gps]
    has_gps = len(gps) >= 2
    for point in points:
        if previous is not None and previous.has_gps and point.has_gps:
            distance += haversine_m(previous.lat, previous.lng, point.lat, point.lng)
        if point.time is None:
            previous = point
            continue
        time = _as_naive_utc(point.time)
        if start is None:
            start = time
        rows.append((time, distance, (time - start).total_seconds()))
        previous = point
    if len(rows) < 2 and has_gps:
        return []
    if not rows and distance_m:
        return []
    return rows


def _lookup_distance(
    lookup: list[tuple[datetime, float, float]], time: datetime
) -> tuple[float, Optional[float]]:
    time = _as_naive_utc(time)
    if time <= lookup[0][0]:
        return lookup[0][1], lookup[0][2]
    if time >= lookup[-1][0]:
        return lookup[-1][1], lookup[-1][2]
    for left, right in zip(lookup, lookup[1:]):
        if time <= right[0]:
            span = (right[0] - left[0]).total_seconds()
            t = 0.0 if span <= 0 else (time - left[0]).total_seconds() / span
            distance = left[1] + (right[1] - left[1]) * t
            elapsed = left[2] + (right[2] - left[2]) * t
            return distance, round(elapsed, 1)
    return lookup[-1][1], lookup[-1][2]
