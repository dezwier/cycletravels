from __future__ import annotations

from dataclasses import dataclass
from datetime import date, datetime, timezone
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


def get_activity_stats(
    db: Session,
    profile_id: UUID,
    today: Optional[date] = None,
    *,
    include_charts: bool = False,
    include_exploration: bool = False,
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
