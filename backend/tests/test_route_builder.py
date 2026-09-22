from unittest.mock import MagicMock

import httpx
import pytest

from app.core.config import settings
from app.services.route_builder import (
    RouteBuilderConfigError,
    RouteBuilderUpstreamError,
    build_custom_model,
    downsample_elevation_profile,
    match_surface,
    preview_route,
)


def test_all_null_prefs_omit_custom_model():
    assert build_custom_model(None, None, None) is None


def test_surface_paved_forbids_unpaved():
    model = build_custom_model(0.0, None, None)
    assert model is not None
    rules = model["priority"]
    assert any("GRAVEL" in rule["if"] and rule["multiply_by"] == "0.00" for rule in rules)
    assert any("TRACK" in rule["if"] for rule in rules)
    assert "distance_influence" not in model


def test_surface_mid_has_no_surface_rules():
    model = build_custom_model(0.5, None, None)
    assert model is None


def test_surface_unpaved_boosts_gravel():
    model = build_custom_model(1.0, None, None)
    assert model is not None
    gravel = next(rule for rule in model["priority"] if "GRAVEL" in rule["if"])
    assert float(gravel["multiply_by"]) > 1.0
    paved = next(rule for rule in model["priority"] if "PAVED" in rule["if"])
    assert float(paved["multiply_by"]) < 1.0


def test_direct_sets_high_distance_influence():
    model = build_custom_model(None, 0.0, None)
    assert model == {"distance_influence": 150.0}


def test_scenic_boosts_bike_network():
    model = build_custom_model(None, 1.0, None)
    assert model is not None
    assert model["distance_influence"] == 0.0
    conditions = [rule["if"] for rule in model["priority"]]
    assert any("bike_network" in item for item in conditions)
    assert any("CYCLEWAY" in item for item in conditions)


def test_flat_penalizes_slope():
    model = build_custom_model(None, None, 0.0)
    assert model is not None
    slopes = [rule for rule in model["priority"] if "average_slope" in rule["if"]]
    assert len(slopes) == 2
    assert float(slopes[0]["multiply_by"]) < 0.5


def test_hills_ok_omits_slope_rules():
    assert build_custom_model(None, None, 1.0) is None


def test_combined_prefs_keep_each_axis():
    model = build_custom_model(0.0, 0.2, 0.0)
    assert model is not None
    blob = str(model)
    assert "GRAVEL" in blob
    assert "distance_influence" in model
    assert "average_slope" in blob


def test_preview_requires_api_key(monkeypatch):
    monkeypatch.setattr(settings, "GRAPHHOPPER_API_KEY", None)
    with pytest.raises(RouteBuilderConfigError):
        preview_route([[4.0, 51.0], [4.1, 51.1]])


def test_preview_parses_graphhopper_path(monkeypatch):
    monkeypatch.setattr(settings, "GRAPHHOPPER_API_KEY", "test-key")
    captured: dict = {}

    class FakeClient:
        def __init__(self, timeout=None):
            pass

        def post(self, url, params=None, json=None):
            captured["url"] = url
            captured["params"] = params
            captured["json"] = json
            response = MagicMock()
            response.status_code = 200
            response.json.return_value = {
                "paths": [
                    {
                        "distance": 1234.5,
                        "ascend": 40.0,
                        "descend": 12.0,
                        "time": 540000,
                        "points": {
                            "type": "LineString",
                            "coordinates": [[4.0, 51.0, 10], [4.1, 51.1, 12]],
                        },
                    }
                ]
            }
            return response

        def close(self):
            pass

    result = preview_route(
        [[4.0, 51.0], [4.2, 51.2]],
        surface=0.0,
        client=FakeClient(),
    )
    assert result.distance_m == 1234.5
    assert result.elevation_m == 40.0
    assert result.elevation_loss_m == 12.0
    assert result.duration_s == 540
    assert result.coordinates == [[4.0, 51.0], [4.1, 51.1]]
    assert result.elevations == [10.0, 12.0]
    assert result.elevation_profile[0]["ele_m"] == 10.0
    assert result.elevation_profile[-1]["ele_m"] == 12.0
    assert captured["json"]["profile"] == "bike"
    assert captured["json"]["ch.disable"] is True
    assert captured["json"]["custom_model"]["priority"]
    assert captured["params"]["key"] == "test-key"


def test_preview_without_prefs_skips_custom_model(monkeypatch):
    monkeypatch.setattr(settings, "GRAPHHOPPER_API_KEY", "test-key")
    captured: dict = {}

    class FakeClient:
        def post(self, url, params=None, json=None):
            captured["json"] = json
            response = MagicMock()
            response.status_code = 200
            response.json.return_value = {
                "paths": [
                    {
                        "distance": 10,
                        "ascend": 0,
                        "points": {"coordinates": [[4.0, 51.0], [4.1, 51.1]]},
                    }
                ]
            }
            return response

        def close(self):
            pass

    preview_route([[4.0, 51.0], [4.1, 51.1]], client=FakeClient())
    assert "custom_model" not in captured["json"]
    assert "ch.disable" not in captured["json"]
    assert captured["json"]["details"] == ["surface"]


def test_preview_upstream_error(monkeypatch):
    monkeypatch.setattr(settings, "GRAPHHOPPER_API_KEY", "test-key")

    class FakeClient:
        def post(self, url, params=None, json=None):
            response = MagicMock()
            response.status_code = 400
            response.text = "Cannot find point"
            return response

        def close(self):
            pass

    with pytest.raises(RouteBuilderUpstreamError, match="Cannot find point"):
        preview_route([[4.0, 51.0], [4.1, 51.1]], client=FakeClient())


def test_preview_retries_without_flexible_mode(monkeypatch):
    monkeypatch.setattr(settings, "GRAPHHOPPER_API_KEY", "test-key")
    calls: list[dict] = []

    class FakeClient:
        def post(self, url, params=None, json=None, **_kwargs):
            calls.append(json or {})
            response = MagicMock()
            if json and json.get("ch.disable"):
                response.status_code = 400
                response.text = (
                    '{"message":"free packages cannot use flexible mode"}'
                )
                response.json.return_value = {
                    "message": "free packages cannot use flexible mode"
                }
                return response
            response.status_code = 200
            response.json.return_value = {
                "paths": [
                    {
                        "distance": 10,
                        "ascend": 0,
                        "points": {"coordinates": [[4.0, 51.0], [4.1, 51.1]]},
                    }
                ]
            }
            return response

        def close(self):
            pass

    result = preview_route(
        [[4.0, 51.0], [4.1, 51.1]],
        surface=0.0,
        client=FakeClient(),
    )
    assert len(calls) == 2
    assert calls[0]["ch.disable"] is True
    assert "ch.disable" not in calls[1]
    assert "custom_model" not in calls[1]
    assert result.coordinates == [[4.0, 51.0], [4.1, 51.1]]


def test_preview_extracts_json_error_message(monkeypatch):
    monkeypatch.setattr(settings, "GRAPHHOPPER_API_KEY", "test-key")

    class FakeClient:
        def post(self, url, params=None, json=None, **_kwargs):
            response = MagicMock()
            response.status_code = 400
            response.text = '{"message":"Cannot find point 0"}'
            response.json.return_value = {"message": "Cannot find point 0"}
            return response

        def close(self):
            pass

    with pytest.raises(
        RouteBuilderUpstreamError,
        match="Cannot find point 0",
    ):
        preview_route([[4.0, 51.0], [4.1, 51.1]], client=FakeClient())


def test_preview_http_error(monkeypatch):
    monkeypatch.setattr(settings, "GRAPHHOPPER_API_KEY", "test-key")

    class FakeClient:
        def post(self, url, params=None, json=None):
            raise httpx.ConnectError("offline")

        def close(self):
            pass

    with pytest.raises(RouteBuilderUpstreamError, match="Could not reach"):
        preview_route([[4.0, 51.0], [4.1, 51.1]], client=FakeClient())


def test_preview_attaches_surface_mix(monkeypatch):
    monkeypatch.setattr(settings, "GRAPHHOPPER_API_KEY", "test-key")
    captured: dict = {}

    class FakeClient:
        def post(self, url, params=None, json=None):
            captured["json"] = json
            response = MagicMock()
            response.status_code = 200
            response.json.return_value = {
                "paths": [
                    {
                        "distance": 200,
                        "ascend": 5,
                        "descend": 1,
                        "time": 1000,
                        "points": {
                            "coordinates": [
                                [4.0, 51.0, 10],
                                [4.01, 51.0, 12],
                                [4.02, 51.0, 11],
                            ]
                        },
                        "details": {
                            "surface": [[0, 2, "asphalt"], [2, 3, "gravel"]],
                        },
                    }
                ]
            }
            return response

        def close(self):
            pass

    result = preview_route([[4.0, 51.0], [4.02, 51.0]], client=FakeClient())
    assert captured["json"]["details"] == ["surface"]
    assert [sample["surface"] for sample in result.elevation_profile] == [
        "paved",
        "paved",
        "gravel",
    ]
    surfaces = {item["surface"] for item in result.surface_mix}
    assert surfaces == {"paved", "gravel"}
    assert sum(item["fraction"] for item in result.surface_mix) == pytest.approx(1, abs=0.02)


def test_downsample_keeps_elevation_peaks():
    samples = [
        {"d_m": float(i), "ele_m": 100.0 if i == 503 else 10.0, "surface": "paved"}
        for i in range(1001)
    ]
    down = downsample_elevation_profile(samples, cap=40)
    assert len(down) <= 40
    assert down[0]["d_m"] == 0
    assert down[-1]["d_m"] == 1000
    assert any(sample["ele_m"] == 100.0 for sample in down)


def test_match_surface_posts_gpx(monkeypatch):
    monkeypatch.setattr(settings, "GRAPHHOPPER_API_KEY", "test-key")
    captured: dict = {}

    class FakeClient:
        def post(self, url, params=None, json=None, content=None, headers=None):
            captured["url"] = url
            captured["params"] = params
            captured["json"] = json
            captured["content"] = content
            captured["headers"] = headers
            response = MagicMock()
            response.status_code = 200
            response.json.return_value = {
                "paths": [
                    {
                        "points": {"coordinates": [[4.0, 51.0, 10], [4.1, 51.1, 12]]},
                        "details": {"surface": [[0, 2, "asphalt"]]},
                    }
                ]
            }
            return response

        def close(self):
            pass

    result = match_surface([[4.0, 51.0], [4.1, 51.1]], client=FakeClient())
    assert captured["json"] is None
    assert captured["headers"]["Content-Type"] == "application/gpx+xml"
    assert "<trkpt lat=\"51.0\" lon=\"4.0\">" in captured["content"]
    assert captured["params"]["profile"] == "bike"
    assert result is not None
    assert result["mix"]

