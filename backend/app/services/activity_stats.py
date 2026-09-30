from __future__ import annotations

from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone
from typing import Optional
from uuid import UUID

from sqlalchemy.orm import Session

from app.models.route import Route
from app.models.user_activity import UserActivity
from app.services.country_lookup import country_code_for
from app.services.exploration import exploration_from_geometries

DAYS_IN_YEAR = 365
_MONTH_STARTS = (0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334)


@dataclass(frozen=True)
class RideRow:
    started_at: Optional[datetime]
    duration_s: Optional[int]
    distance_m: Optional[float]
    elevation_m: Optional[float]
    country_code: Optional[str]


@dataclass(frozen=True)
class HighlightRide:
    activity_id: UUID
    name: Optional[str]
    started_at: Optional[datetime]
    duration_s: Optional[int]
    elapsed_s: Optional[int]
    distance_m: Optional[float]
    elevation_m: Optional[float]
    speed_profile: Optional[list] = None
    hr_profile: Optional[list] = None
    power_profile: Optional[list] = None


_FASTEST_TARGETS_M = (
    ("fastest_20k", 20_000),
    ("fastest_50k", 50_000),
    ("fastest_100k", 100_000),
)
_ROLLING_WINDOWS = (("km_7d", 7), ("km_30d", 30))


def month_day_index(month: int, day: int) -> int:
    """0-based index into a 365-day year; Feb 29 folds onto Feb 28."""
    if month == 2 and day == 29:
        day = 28
    return _MONTH_STARTS[month - 1] + day - 1


def today_doy(today: date) -> int:
    """1-based day-of-year on the 365-day axis."""
    return month_day_index(today.month, today.day) + 1


def _as_utc_date(value: datetime) -> date:
    if value.tzinfo is not None:
        return value.astimezone(timezone.utc).date()
    return value.date()


def _empty_period() -> dict:
    return {
        "trips": 0,
        "km": 0.0,
        "elevation_m": 0.0,
        "countries": 0,
        "days": 0,
        "tiles": 0,
        "duration_s": 0,
        "avg_kmh": 0.0,
    }


def _period_stats(rides: list[RideRow]) -> dict:
    trips = 0
    distance_m = 0.0
    elevation_m = 0.0
    duration_s = 0
    timed_distance_m = 0.0
    days: set[date] = set()
    countries: set[str] = set()
    for ride in rides:
        trips += 1
        km_m = float(ride.distance_m or 0)
        distance_m += km_m
        elevation_m += float(ride.elevation_m or 0)
        seconds = int(ride.duration_s or 0)
        if seconds > 0:
            duration_s += seconds
            timed_distance_m += km_m
        if ride.started_at is not None:
            days.add(_as_utc_date(ride.started_at))
        if ride.country_code:
            countries.add(ride.country_code)
    km = distance_m / 1000.0
    avg_kmh = (timed_distance_m / 1000.0) / (duration_s / 3600.0) if duration_s > 0 else 0.0
    return {
        "trips": trips,
        "km": round(km, 1),
        "elevation_m": round(elevation_m, 1),
        "countries": len(countries),
        "days": len(days),
        "tiles": 0,
        "duration_s": duration_s,
        "avg_kmh": round(avg_kmh, 1),
    }


def _cumulative_for_year(rides: list[RideRow], year: int, today: date) -> dict:
    daily = [0.0] * DAYS_IN_YEAR
    for ride in rides:
        if ride.started_at is None:
            continue
        started = _as_utc_date(ride.started_at)
        if started.year != year:
            continue
        daily[month_day_index(started.month, started.day)] += float(ride.distance_m or 0) / 1000.0
    cumulative = [0.0] * DAYS_IN_YEAR
    running = 0.0
    for i, day_km in enumerate(daily):
        running += day_km
        cumulative[i] = round(running, 1)
    cutoff = month_day_index(today.month, today.day)
    if year == today.year:
        last = cumulative[cutoff]
        for i in range(cutoff + 1, DAYS_IN_YEAR):
            cumulative[i] = last
    km_at_today = cumulative[cutoff]
    return {
        "year": year,
        "cumulative_km": cumulative,
        "km_at_today": km_at_today,
    }


def _heatmap_for_year(rides: list[RideRow], year: int, today: date) -> dict:
    start = date(year, 1, 1)
    end = date(year, 12, 31)
    length = (end - start).days + 1
    cells: list[Optional[float]] = [0.0] * length
    for ride in rides:
        if ride.started_at is None:
            continue
        started = _as_utc_date(ride.started_at)
        if started.year != year:
            continue
        idx = (started - start).days
        cells[idx] = round((cells[idx] or 0.0) + float(ride.distance_m or 0) / 1000.0, 1)
    if year == today.year:
        future_from = (today - start).days + 1
        for i in range(max(future_from, 0), length):
            cells[i] = None
    return {"year": year, "start": start.isoformat(), "cells": cells}


def build_stats(
    rides: list[RideRow],
    today: Optional[date] = None,
    *,
    include_charts: bool = True,
) -> dict:
    today = today or datetime.now(timezone.utc).date()
    dated = [ride for ride in rides if ride.started_at is not None]
    this_year_rides = [ride for ride in dated if _as_utc_date(ride.started_at).year == today.year]
    charts: dict = {"today_doy": today_doy(today), "years": [], "heatmaps": []}
    if include_charts:
        years = sorted({_as_utc_date(ride.started_at).year for ride in dated}, reverse=True)
        charts = {
            "today_doy": today_doy(today),
            "years": [_cumulative_for_year(dated, year, today) for year in years],
            "heatmaps": [_heatmap_for_year(dated, year, today) for year in years],
        }
    return {
        "this_year": _period_stats(this_year_rides) if this_year_rides else _empty_period(),
        "all_time": _period_stats(rides) if rides else _empty_period(),
        "charts": charts,
    }


def empty_best_efforts() -> dict:
    return {
        "longest": None,
        "biggest": None,
        "fastest_20k": None,
        "fastest_50k": None,
        "fastest_100k": None,
        "km_7d": None,
        "km_30d": None,
    }


def _effort_ref(ride: HighlightRide) -> dict:
    return {
        "activity_id": ride.activity_id,
        "started_at": ride.started_at,
        "name": ride.name,
    }


def _started_before(candidate: HighlightRide, incumbent: HighlightRide) -> bool:
    if candidate.started_at is None:
        return False
    if incumbent.started_at is None:
        return True
    return candidate.started_at < incumbent.started_at


def _pick_extreme(
    rides: list[HighlightRide],
    value_of,
    *,
    larger: bool,
) -> Optional[HighlightRide]:
    chosen: Optional[HighlightRide] = None
    chosen_value: Optional[float] = None
    for ride in rides:
        value = value_of(ride)
        if value is None or value <= 0:
            continue
        if chosen is None or chosen_value is None:
            chosen = ride
            chosen_value = value
            continue
        if value != chosen_value:
            if (value > chosen_value) if larger else (value < chosen_value):
                chosen = ride
                chosen_value = value
            continue
        if _started_before(ride, chosen):
            chosen = ride
            chosen_value = value
    return chosen


def _monotonic_timed_distances(profile) -> list[tuple[float, float]]:
    """Distance/elapsed samples, dropping backward GPS noise."""
    if not isinstance(profile, list):
        return []
    raw: list[tuple[float, float]] = []
    for sample in profile:
        if not isinstance(sample, dict):
            continue
        distance = sample.get("d_m")
        elapsed = sample.get("t_s")
        if distance is None or elapsed is None:
            continue
        raw.append((float(distance), float(elapsed)))
    raw.sort(key=lambda item: (item[0], item[1]))
    points: list[tuple[float, float]] = []
    for distance, elapsed in raw:
        if not points or distance > points[-1][0]:
            points.append((distance, elapsed))
            continue
        if distance == points[-1][0] and elapsed >= points[-1][1]:
            points[-1] = (distance, elapsed)
    return points


def fastest_elapsed_s(profile, target_m: float) -> Optional[float]:
    """Shortest elapsed seconds to cover exactly target_m along a ride.

    The start of the window is interpolated between samples so the distance
    is exact. t_s is elapsed from the ride start, so the difference includes
    stops.
    """
    points = _monotonic_timed_distances(profile)
    if len(points) < 2 or target_m <= 0:
        return None
    best: Optional[float] = None
    left = 0
    for right in range(len(points)):
        right_d, right_t = points[right]
        while left + 1 <= right and right_d - points[left + 1][0] >= target_m:
            left += 1
        if right_d - points[left][0] < target_m or left >= right:
            continue
        left_d, left_t = points[left]
        nxt_d, nxt_t = points[left + 1]
        span_d = nxt_d - left_d
        if span_d <= 0:
            continue
        start_d = right_d - target_m
        frac = min(1.0, max(0.0, (start_d - left_d) / span_d))
        start_t = left_t + (nxt_t - left_t) * frac
        elapsed = right_t - start_t
        if elapsed <= 0:
            continue
        if best is None or elapsed < best:
            best = elapsed
    if best is None:
        return None
    return round(best, 1)


def _best_fastest(rides: list[HighlightRide], target_m: float) -> Optional[dict]:
    chosen: Optional[HighlightRide] = None
    chosen_s: Optional[float] = None
    for ride in rides:
        if float(ride.distance_m or 0) < target_m:
            continue
        elapsed = fastest_elapsed_s(ride.speed_profile, target_m)
        if elapsed is None:
            continue
        if chosen is None or chosen_s is None or elapsed < chosen_s:
            chosen = ride
            chosen_s = elapsed
            continue
        if elapsed == chosen_s and _started_before(ride, chosen):
            chosen = ride
    if chosen is None or chosen_s is None:
        return None
    return {
        **_effort_ref(chosen),
        "distance_m": target_m,
        "elapsed_s": chosen_s,
    }


def _outranks_distance(candidate: HighlightRide, incumbent: HighlightRide) -> bool:
    candidate_m = float(candidate.distance_m or 0)
    incumbent_m = float(incumbent.distance_m or 0)
    if candidate_m != incumbent_m:
        return candidate_m > incumbent_m
    if candidate.started_at is None:
        return False
    if incumbent.started_at is None:
        return True
    return candidate.started_at > incumbent.started_at


def _best_rolling(rides: list[HighlightRide], days: int) -> Optional[dict]:
    by_day: dict[date, list[HighlightRide]] = {}
    for ride in rides:
        if ride.started_at is None or float(ride.distance_m or 0) <= 0:
            continue
        by_day.setdefault(_as_utc_date(ride.started_at), []).append(ride)
    if not by_day:
        return None
    dates = sorted(by_day)
    best_m = 0.0
    best_end: Optional[date] = None
    best_ride: Optional[HighlightRide] = None
    for end in dates:
        start = end - timedelta(days=days - 1)
        total = 0.0
        longest: Optional[HighlightRide] = None
        for day in dates:
            if day < start or day > end:
                continue
            for ride in by_day[day]:
                total += float(ride.distance_m or 0)
                if longest is None or _outranks_distance(ride, longest):
                    longest = ride
        if longest is None:
            continue
        if total > best_m or (
            total == best_m and best_end is not None and end > best_end
        ):
            best_m = total
            best_end = end
            best_ride = longest
    if best_ride is None or best_end is None or best_m <= 0:
        return None
    return {
        **_effort_ref(best_ride),
        "days": days,
        "km": round(best_m / 1000.0, 1),
        "ended_on": best_end,
    }


def _series_average(profile, value_key: str) -> Optional[float]:
    if not isinstance(profile, list):
        return None
    samples: list[tuple[Optional[float], float]] = []
    for sample in profile:
        if not isinstance(sample, dict):
            continue
        raw = sample.get(value_key)
        if raw is None:
            continue
        value = float(raw)
        if value <= 0:
            continue
        elapsed = sample.get("t_s")
        samples.append((None if elapsed is None else float(elapsed), value))
    if not samples:
        return None
    timed = sorted((t, value) for t, value in samples if t is not None)
    if len(timed) >= 2:
        weighted = 0.0
        weight = 0.0
        for index in range(1, len(timed)):
            dt = timed[index][0] - timed[index - 1][0]
            if dt <= 0:
                continue
            weighted += dt * (timed[index - 1][1] + timed[index][1]) / 2.0
            weight += dt
        if weight > 0:
            return round(weighted / weight, 1)
    return round(sum(value for _, value in samples) / len(samples), 1)


def _avg_kmh(ride: HighlightRide) -> Optional[float]:
    meters = float(ride.distance_m or 0)
    if meters <= 0:
        return None
    seconds = ride.elapsed_s if ride.elapsed_s and ride.elapsed_s > 0 else ride.duration_s
    if not seconds or seconds <= 0:
        return None
    return round((meters / 1000.0) / (seconds / 3600.0), 1)


def _evolution_point(ride: HighlightRide) -> Optional[dict]:
    if ride.started_at is None:
        return None
    return {
        "id": ride.activity_id,
        "started_at": ride.started_at,
        "distance_m": ride.distance_m,
        "elevation_m": ride.elevation_m,
        "avg_kmh": _avg_kmh(ride),
        "avg_hr": _series_average(ride.hr_profile, "bpm"),
        "avg_power": _series_average(ride.power_profile, "w"),
    }


def build_highlights(rides: list[HighlightRide]) -> dict:
    efforts = empty_best_efforts()
    longest = _pick_extreme(
        rides, lambda ride: float(ride.distance_m or 0), larger=True
    )
    if longest is not None:
        efforts["longest"] = {
            **_effort_ref(longest),
            "distance_m": float(longest.distance_m or 0),
        }
    biggest = _pick_extreme(
        rides, lambda ride: float(ride.elevation_m or 0), larger=True
    )
    if biggest is not None:
        efforts["biggest"] = {
            **_effort_ref(biggest),
            "elevation_m": float(biggest.elevation_m or 0),
        }
    for key, target_m in _FASTEST_TARGETS_M:
        efforts[key] = _best_fastest(rides, target_m)
    for key, days in _ROLLING_WINDOWS:
        efforts[key] = _best_rolling(rides, days)
    evolution = []
    for ride in rides:
        point = _evolution_point(ride)
        if point is not None:
            evolution.append(point)
    evolution.sort(key=lambda point: (point["started_at"], str(point["id"])))
    return {"best_efforts": efforts, "evolution": evolution}


def backfill_country_codes(db: Session, profile_id: UUID) -> None:
    pending = (
        db.query(UserActivity)
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.duplicate_of_id.is_(None),
            UserActivity.country_code.is_(None),
            UserActivity.start_lat.isnot(None),
            UserActivity.start_lng.isnot(None),
        )
        .all()
    )
    if not pending:
        return
    changed = False
    for row in pending:
        code = country_code_for(row.start_lat, row.start_lng)
        if code:
            row.country_code = code
            changed = True
    if changed:
        db.commit()


def fetch_canonical_rides(db: Session, profile_id: UUID) -> list[RideRow]:
    rows = (
        db.query(
            UserActivity.started_at,
            UserActivity.duration_s,
            UserActivity.distance_m,
            UserActivity.elevation_m,
            UserActivity.country_code,
        )
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.duplicate_of_id.is_(None),
        )
        .all()
    )
    return [
        RideRow(
            started_at=row.started_at,
            duration_s=row.duration_s,
            distance_m=row.distance_m,
            elevation_m=row.elevation_m,
            country_code=row.country_code,
        )
        for row in rows
    ]


def fetch_canonical_geometries(db: Session, profile_id: UUID) -> list:
    rows = (
        db.query(UserActivity.geometry_simplified)
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.duplicate_of_id.is_(None),
            UserActivity.geometry_simplified.isnot(None),
        )
        .all()
    )
    return [row[0] for row in rows]


# One entry per profile. The map walk is the slow part of the profile screen.
_exploration_cache: dict[tuple, dict] = {}


def _exploration_key(db: Session, profile_id: UUID) -> tuple:
    from sqlalchemy import func

    count, latest, distance = (
        db.query(
            func.count(UserActivity.id),
            func.max(UserActivity.created_at),
            func.coalesce(func.sum(UserActivity.distance_m), 0),
        )
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.duplicate_of_id.is_(None),
        )
        .one()
    )
    return (
        str(profile_id),
        int(count or 0),
        None if latest is None else latest.isoformat(),
        round(float(distance or 0), 1),
    )


def exploration_for_profile(db: Session, profile_id: UUID) -> dict:
    key = _exploration_key(db, profile_id)
    cached = _exploration_cache.get(key)
    if cached is not None:
        return cached
    payload = exploration_from_geometries(fetch_canonical_geometries(db, profile_id))
    _exploration_cache[key] = payload
    if len(_exploration_cache) > 8:
        oldest = next(iter(_exploration_cache))
        if oldest != key:
            _exploration_cache.pop(oldest, None)
    return payload


def fetch_highlight_rides(db: Session, profile_id: UUID) -> list[HighlightRide]:
    rows = (
        db.query(
            UserActivity.id,
            UserActivity.name,
            UserActivity.started_at,
            UserActivity.duration_s,
            UserActivity.elapsed_s,
            UserActivity.distance_m,
            UserActivity.elevation_m,
            UserActivity.hr_profile,
            UserActivity.power_profile,
        )
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.duplicate_of_id.is_(None),
        )
        .all()
    )
    long_ids = [row.id for row in rows if float(row.distance_m or 0) >= 20_000]
    speeds = {}
    if long_ids:
        speed_rows = (
            db.query(UserActivity.id, UserActivity.speed_profile)
            .filter(UserActivity.id.in_(long_ids))
            .all()
        )
        speeds = {row.id: row.speed_profile for row in speed_rows}
    return [
        HighlightRide(
            activity_id=row.id,
            name=row.name,
            started_at=row.started_at,
            duration_s=row.duration_s,
            elapsed_s=row.elapsed_s,
            distance_m=row.distance_m,
            elevation_m=row.elevation_m,
            speed_profile=speeds.get(row.id),
            hr_profile=row.hr_profile,
            power_profile=row.power_profile,
        )
        for row in rows
    ]


def get_activity_stats(
    db: Session,
    profile_id: UUID,
    today: Optional[date] = None,
    *,
    include_charts: bool = False,
    include_exploration: bool = False,
    include_highlights: bool = False,
) -> dict:
    backfill_country_codes(db, profile_id)
    payload = build_stats(
        fetch_canonical_rides(db, profile_id),
        today=today,
        include_charts=include_charts,
    )
    payload["exploration"] = (
        exploration_for_profile(db, profile_id)
        if include_exploration
        else {"country_codes": [], "cells": []}
    )
    if include_highlights:
        highlights = build_highlights(fetch_highlight_rides(db, profile_id))
        payload["best_efforts"] = highlights["best_efforts"]
        payload["evolution"] = highlights["evolution"]
    else:
        payload["best_efforts"] = empty_best_efforts()
        payload["evolution"] = []
    return payload


def fetch_story_rides(db: Session, story_id: UUID) -> list[RideRow]:
    rows = (
        db.query(UserActivity)
        .filter(
            UserActivity.story_id == story_id,
            UserActivity.duplicate_of_id.is_(None),
        )
        .all()
    )
    return [
        RideRow(
            started_at=row.started_at,
            duration_s=row.duration_s,
            distance_m=row.distance_m,
            elevation_m=row.elevation_m,
            country_code=row.country_code,
        )
        for row in rows
    ]


def get_story_stats(db: Session, story_id: UUID) -> dict:
    return _period_stats(fetch_story_rides(db, story_id))


def get_planned_story_stats(db: Session, story_id: UUID) -> dict:
    rows = db.query(Route).filter(Route.story_id == story_id).all()
    return _period_stats(
        [
            RideRow(
                started_at=row.created_at,
                duration_s=row.duration_s,
                distance_m=row.distance_m,
                elevation_m=row.elevation_gain_m
                if row.elevation_gain_m is not None
                else row.elevation,
                country_code=None,
            )
            for row in rows
        ]
    )
