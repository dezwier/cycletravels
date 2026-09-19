from datetime import datetime

from app.services.activity_stats import RideRow, build_stats, month_day_index, today_doy
from app.services.country_lookup import country_code_for


def _ride(
    started,
    *,
    distance_m=10000.0,
    duration_s=1800,
    elevation_m=50.0,
    country_code="BE",
):
    return RideRow(
        started_at=started,
        duration_s=duration_s,
        distance_m=distance_m,
        elevation_m=elevation_m,
        country_code=country_code,
    )


def test_month_day_index_matches_non_leap_doy():
    assert month_day_index(1, 1) == 0
    assert month_day_index(9, 19) == 261
    assert month_day_index(2, 29) == month_day_index(2, 28)
    assert today_doy(datetime(2026, 9, 19).date()) == 262


def test_empty_stats():
    payload = build_stats([], today=datetime(2026, 9, 19).date())
    assert payload["all_time"]["trips"] == 0
    assert payload["this_year"]["km"] == 0
    assert payload["charts"]["years"] == []
    assert payload["charts"]["today_doy"] == 262
    assert payload["charts"]["heatmaps"] == []


def test_year_split_and_all_time_includes_undated():
    today = datetime(2026, 9, 19).date()
    rides = [
        _ride(datetime(2026, 3, 1), distance_m=20000, duration_s=3600, country_code="BE"),
        _ride(datetime(2025, 6, 1), distance_m=30000, duration_s=5400, country_code="FR"),
        _ride(None, distance_m=5000, duration_s=600, country_code="NL"),
    ]
    payload = build_stats(rides, today=today)
    assert payload["this_year"]["trips"] == 1
    assert payload["this_year"]["km"] == 20.0
    assert payload["this_year"]["countries"] == 1
    assert payload["this_year"]["days"] == 1
    assert payload["all_time"]["trips"] == 3
    assert payload["all_time"]["km"] == 55.0
    assert payload["all_time"]["countries"] == 3
    assert payload["all_time"]["days"] == 2


def test_avg_speed_excludes_zero_duration():
    today = datetime(2026, 9, 19).date()
    rides = [
        _ride(datetime(2026, 4, 1), distance_m=36000, duration_s=3600),
        _ride(datetime(2026, 4, 2), distance_m=100000, duration_s=0),
        _ride(datetime(2026, 4, 3), distance_m=20000, duration_s=None),
    ]
    payload = build_stats(rides, today=today)
    assert payload["this_year"]["km"] == 156.0
    assert payload["this_year"]["duration_s"] == 3600
    assert payload["this_year"]["avg_kmh"] == 36.0


def test_cumulative_km_at_today_and_this_year_flattens():
    today = datetime(2026, 9, 19).date()
    rides = [
        _ride(datetime(2026, 1, 1), distance_m=10000),
        _ride(datetime(2026, 9, 19), distance_m=20000),
        _ride(datetime(2025, 9, 19), distance_m=40000),
        _ride(datetime(2025, 12, 31), distance_m=10000),
    ]
    payload = build_stats(rides, today=today)
    years = {row["year"]: row for row in payload["charts"]["years"]}
    assert years[2026]["km_at_today"] == 30.0
    assert years[2025]["km_at_today"] == 40.0
    assert years[2026]["cumulative_km"][0] == 10.0
    assert years[2026]["cumulative_km"][261] == 30.0
    assert years[2026]["cumulative_km"][364] == 30.0
    assert years[2025]["cumulative_km"][261] == 40.0
    assert years[2025]["cumulative_km"][364] == 50.0


def test_heatmap_per_year_and_future_null_only_this_year():
    today = datetime(2026, 9, 19).date()
    rides = [
        _ride(datetime(2026, 1, 1), distance_m=12500),
        _ride(datetime(2026, 1, 1), distance_m=7500),
        _ride(datetime(2025, 9, 19), distance_m=50000),
    ]
    heatmaps = {row["year"]: row for row in build_stats(rides, today=today)["charts"]["heatmaps"]}
    assert heatmaps[2026]["cells"][0] == 20.0
    assert heatmaps[2026]["cells"][261] == 0.0
    assert heatmaps[2026]["cells"][262] is None
    assert len(heatmaps[2026]["cells"]) == 365
    assert heatmaps[2025]["cells"][261] == 50.0
    assert heatmaps[2025]["cells"][262] == 0.0
    assert None not in heatmaps[2025]["cells"]


def test_country_lookup_brussels():
    assert country_code_for(50.85, 4.35) == "BE"
    assert country_code_for(None, 4.35) is None
