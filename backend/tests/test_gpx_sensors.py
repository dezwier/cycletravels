from datetime import datetime, timedelta, timezone

from app.services.gpx_parse import (
    TrackPoint,
    content_hash,
    gpx_from_streams,
    parse_gpx_bytes,
)
from app.services.sensor_profile import (
    hr_profile_from_points,
    power_profile_from_points,
    speed_profile_from_points,
    speed_profile_is_current,
)

_METERS_PER_DEG_LAT = 111320.0


def _northbound(speed_ms: float, seconds: int, *, jump_at=None, jump_m=None):
    start = datetime(2024, 6, 1, 8, 0)
    lat = 51.0
    points = [TrackPoint(lat=lat, lng=4.0, time=start)]
    for index in range(1, seconds + 1):
        step = jump_m if jump_at == index else speed_ms
        lat += step / _METERS_PER_DEG_LAT
        points.append(TrackPoint(lat=lat, lng=4.0, time=start + timedelta(seconds=index)))
    return points


def test_gpx_roundtrip_keeps_heart_rate_and_power():
    start = datetime(2024, 6, 1, 8, 0, tzinfo=timezone.utc)
    gpx = gpx_from_streams(
        name="Loop",
        latlng=[[51.0, 4.0], [51.001, 4.001], [51.002, 4.002]],
        altitude=[10, 12, 11],
        times=[0, 10, 20],
        started_at=start,
        heartrate=[140, 148, 152],
        watts=[180, 210, 200],
        velocity=[8.0, 8.5, 9.0],
    )
    parsed = parse_gpx_bytes(gpx)
    assert [p.hr for p in parsed.points] == [140, 148, 152]
    assert [p.power for p in parsed.points] == [180, 210, 200]
    assert [p.speed for p in parsed.points] == [8.0, 8.5, 9.0]
    hr = hr_profile_from_points(parsed.points)
    power = power_profile_from_points(parsed.points)
    assert len(hr) == 3
    assert hr[0]["bpm"] == 140
    assert power[-1]["w"] == 200


def test_gpx_without_extensions_has_no_sensors():
    gpx = gpx_from_streams(
        name="Plain",
        latlng=[[51.0, 4.0], [51.001, 4.001]],
        times=[0, 10],
        started_at=datetime(2024, 6, 1, 8, 0, tzinfo=timezone.utc),
    )
    parsed = parse_gpx_bytes(gpx)
    assert all(p.hr is None and p.power is None and p.speed is None for p in parsed.points)
    assert hr_profile_from_points(parsed.points) == []


def test_speed_profile_from_timed_gps_points():
    start = datetime(2024, 6, 1, 8, 0, tzinfo=timezone.utc)
    gpx = gpx_from_streams(
        name="Loop",
        latlng=[[51.0, 4.0], [51.001, 4.001], [51.002, 4.002]],
        times=[0, 60, 120],
        started_at=start,
    )
    parsed = parse_gpx_bytes(gpx)
    speed = speed_profile_from_points(parsed.points)
    assert len(speed) >= 2
    assert all(0 < sample["kmh"] <= 90 for sample in speed)
    assert speed[0]["d_m"] > 0
    assert speed_profile_is_current(speed)


def test_speed_profile_drops_gps_spikes():
    start = datetime(2024, 6, 1, 8, 0)
    points = [
        TrackPoint(lat=51.0, lng=4.0, time=start),
        TrackPoint(lat=52.0, lng=4.0, time=start + timedelta(seconds=1)),
        TrackPoint(lat=52.001, lng=4.001, time=start + timedelta(seconds=61)),
        TrackPoint(lat=52.002, lng=4.002, time=start + timedelta(seconds=121)),
    ]
    speed = speed_profile_from_points(points)
    assert len(speed) == 2
    assert all(sample["kmh"] <= 90 for sample in speed)


def test_speed_profile_smooths_1hz_gps_jitter():
    points = _northbound(10.0, 30, jump_at=15, jump_m=30.0)
    speed = speed_profile_from_points(points)
    assert len(speed) >= 10
    assert all(sample["kmh"] < 80 for sample in speed)
    steady = [sample["kmh"] for sample in speed if 8 <= (sample.get("t_s") or 0) <= 12]
    assert steady
    assert abs(sum(steady) / len(steady) - 36.0) < 4


def test_speed_profile_prefers_device_speed_over_gps_jumps():
    start = datetime(2024, 6, 1, 8, 0)
    points = [
        TrackPoint(lat=51.0, lng=4.0, time=start, speed=8.0),
        TrackPoint(lat=52.0, lng=4.0, time=start + timedelta(seconds=1), speed=8.0),
        TrackPoint(lat=53.0, lng=4.0, time=start + timedelta(seconds=2), speed=8.0),
    ]
    speed = speed_profile_from_points(points)
    assert len(speed) == 3
    assert all(abs(sample["kmh"] - 28.8) < 0.2 for sample in speed)


def test_content_hash_ignores_sensor_only_tracks():
    points = [
        TrackPoint(time=datetime(2024, 6, 1, 8, 0), hr=140),
        TrackPoint(time=datetime(2024, 6, 1, 8, 1), hr=145),
    ]
    assert content_hash(points) == ""
