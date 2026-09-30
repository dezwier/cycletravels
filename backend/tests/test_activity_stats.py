from datetime import date, datetime
from uuid import uuid4

from app.schemas.activity import ActivityStatsResponse
from app.services.activity_stats import (
    HighlightRide,
    RideRow,
    build_highlights,
    build_stats,
    month_day_index,
    today_doy,
)
from app.services.country_lookup import country_code_for
from app.services.exploration import (
    cell_center,
    cell_index,
    country_code_at,
    densify,
    exploration_from_geometries,
    index_from_features,
)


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


def test_summary_omits_chart_series():
    today = datetime(2026, 9, 19).date()
    rides = [_ride(datetime(2026, 6, 1))]
    payload = build_stats(rides, today=today, include_charts=False)
    assert payload["all_time"]["trips"] == 1
    assert payload["charts"]["years"] == []
    assert payload["charts"]["heatmaps"] == []
    assert payload["charts"]["today_doy"] == 262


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


def _square_country():
    return index_from_features(
        [
            {
                "type": "Feature",
                "properties": {"iso_a2": "ZZ"},
                "geometry": {
                    "type": "Polygon",
                    "coordinates": [
                        [[0, 0], [4, 0], [4, 4], [0, 4], [0, 0]],
                        [[1, 1], [2, 1], [2, 2], [1, 2], [1, 1]],
                    ],
                },
            }
        ]
    )


def test_densify_and_cell_roundtrip():
    line = densify([(4.0, 50.0), (4.0, 50.03)])
    assert line[0] == (4.0, 50.0)
    assert line[-1] == (4.0, 50.03)
    assert len(line) >= 4
    lat_index, lng_index = cell_index(50.85, 4.35)
    lat, lng = cell_center(lat_index, lng_index)
    assert cell_index(lat, lng) == (lat_index, lng_index)


def test_fixture_polygon_assigns_iso_code():
    index = _square_country()
    assert country_code_at(0.5, 0.5, index) == "ZZ"
    assert country_code_at(1.5, 1.5, index) is None
    assert country_code_at(5, 5, index) is None
    inside = exploration_from_geometries(
        [{"type": "LineString", "coordinates": [[0.2, 0.5], [3.0, 0.5]]}],
        index=index,
    )
    assert inside["country_codes"] == ["ZZ"]
    assert len(inside["cells"]) > 10
    hole = exploration_from_geometries(
        [{"type": "LineString", "coordinates": [[1.5, 1.5], [1.5, 1.5]]}],
        index=index,
    )
    assert hole["country_codes"] == []
    assert len(hole["cells"]) == 1


def test_exploration_line_crosses_belgium_and_france():
    payload = exploration_from_geometries(
        [
            {
                "type": "LineString",
                "coordinates": [[4.35, 50.85], [2.3522, 48.8566]],
            }
        ]
    )
    assert "BE" in payload["country_codes"]
    assert "FR" in payload["country_codes"]
    assert payload["cells"]
    assert payload["cells"] == sorted(payload["cells"])
    response = ActivityStatsResponse.model_validate(
        {
            "this_year": {},
            "all_time": {},
            "charts": {"today_doy": 1, "years": [], "heatmaps": []},
            "exploration": payload,
        }
    )
    dumped = response.model_dump()
    assert "BE" in dumped["exploration"]["country_codes"]
    assert "FR" in dumped["exploration"]["country_codes"]
    assert dumped["exploration"]["cells"]
    assert response.best_efforts.longest is None
    assert response.evolution == []


def _highlight(**overrides):
    values = dict(
        activity_id=uuid4(),
        name="Ride",
        started_at=datetime(2026, 6, 1, 8),
        duration_s=3600,
        elapsed_s=3600,
        distance_m=10_000.0,
        elevation_m=100.0,
        speed_profile=None,
        hr_profile=None,
        power_profile=None,
    )
    values.update(overrides)
    return HighlightRide(**values)


def test_longest_and_biggest_pick_different_rides():
    longest = _highlight(
        name="Far",
        distance_m=186_000,
        elevation_m=400,
        started_at=datetime(2024, 3, 12, 7),
    )
    biggest = _highlight(
        name="High",
        distance_m=42_000,
        elevation_m=2410,
        started_at=datetime(2025, 7, 2, 6),
    )
    efforts = build_highlights([biggest, longest])["best_efforts"]
    assert efforts["longest"]["activity_id"] == longest.activity_id
    assert efforts["longest"]["distance_m"] == 186_000
    assert efforts["longest"]["name"] == "Far"
    assert efforts["biggest"]["activity_id"] == biggest.activity_id
    assert efforts["biggest"]["elevation_m"] == 2410


def test_fast_segment_beats_slower_full_ride():
    slow = _highlight(
        distance_m=25_000,
        speed_profile=[{"d_m": 0, "t_s": 0}, {"d_m": 25_000, "t_s": 3600}],
        started_at=datetime(2026, 5, 1, 9),
    )
    fast = _highlight(
        distance_m=25_000,
        speed_profile=[
            {"d_m": 0, "t_s": 0},
            {"d_m": 5_000, "t_s": 1800},
            {"d_m": 25_000, "t_s": 3000},
        ],
        started_at=datetime(2026, 5, 2, 9),
    )
    short = _highlight(
        distance_m=15_000,
        speed_profile=[{"d_m": 0, "t_s": 0}, {"d_m": 20_000, "t_s": 600}],
    )
    efforts = build_highlights([slow, fast, short])["best_efforts"]
    assert efforts["fastest_20k"]["activity_id"] == fast.activity_id
    assert efforts["fastest_20k"]["elapsed_s"] == 1200
    assert efforts["fastest_20k"]["distance_m"] == 20_000
    assert efforts["fastest_50k"] is None
    assert efforts["fastest_100k"] is None


def test_rolling_week_does_not_merge_rides_eight_days_apart():
    first = _highlight(
        distance_m=100_000,
        started_at=datetime(2026, 1, 1, 8),
        elevation_m=10,
    )
    week_later = _highlight(
        distance_m=50_000,
        started_at=datetime(2026, 1, 7, 8),
        elevation_m=10,
    )
    day_eight = _highlight(
        distance_m=40_000,
        started_at=datetime(2026, 1, 8, 8),
        elevation_m=10,
    )
    efforts = build_highlights([first, week_later, day_eight])["best_efforts"]
    assert efforts["km_7d"]["km"] == 150.0
    assert efforts["km_7d"]["ended_on"] == date(2026, 1, 7)
    assert efforts["km_7d"]["activity_id"] == first.activity_id
    assert efforts["km_7d"]["days"] == 7
    assert efforts["km_30d"]["km"] == 190.0
    assert efforts["km_30d"]["ended_on"] == date(2026, 1, 8)
    assert efforts["km_30d"]["activity_id"] == first.activity_id


def test_evolution_uses_elapsed_speed_and_sensor_averages():
    ride = _highlight(
        distance_m=36_000,
        elapsed_s=3600,
        duration_s=1800,
        elevation_m=420,
        hr_profile=[
            {"d_m": 0, "t_s": 0, "bpm": 100},
            {"d_m": 1000, "t_s": 10, "bpm": 140},
        ],
        power_profile=[
            {"d_m": 0, "t_s": 0, "w": 180},
            {"d_m": 1000, "t_s": 10, "w": 220},
        ],
    )
    moving_only = _highlight(
        distance_m=36_000,
        elapsed_s=None,
        duration_s=1800,
        started_at=datetime(2026, 6, 2, 8),
    )
    undated = _highlight(started_at=None, distance_m=99_000)
    payload = build_highlights([ride, moving_only, undated])
    points = {point["id"]: point for point in payload["evolution"]}
    assert undated.activity_id not in points
    assert points[ride.activity_id]["avg_kmh"] == 36.0
    assert points[ride.activity_id]["avg_hr"] == 120.0
    assert points[ride.activity_id]["avg_power"] == 200.0
    assert points[ride.activity_id]["elevation_m"] == 420
    assert points[moving_only.activity_id]["avg_kmh"] == 72.0
    response = ActivityStatsResponse.model_validate(
        {
            "this_year": {},
            "all_time": {},
            "charts": {"today_doy": 1, "years": [], "heatmaps": []},
            **payload,
        }
    )
    assert response.best_efforts.longest.activity_id == undated.activity_id
    assert response.evolution[0].avg_hr == 120.0
