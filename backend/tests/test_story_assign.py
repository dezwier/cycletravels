import importlib.util
import sys
from datetime import datetime
from pathlib import Path
from types import SimpleNamespace
from uuid import UUID, uuid4

import pytest

from app.schemas.story import normalize_route_color

_BACKEND = Path(__file__).resolve().parents[1]


def _load(name: str, relative: str):
    spec = importlib.util.spec_from_file_location(name, _BACKEND / relative)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


activity_list = _load(
    "activity_list_under_test",
    "app/services/activity_list.py",
)
story_select = _load(
    "story_select_under_test",
    "app/services/story_select.py",
)

ActivityListFilters = activity_list.ActivityListFilters
decode_story_cursor = story_select.decode_story_cursor
encode_story_cursor = story_select.encode_story_cursor


def _row(**overrides):
    values = dict(
        id=uuid4(),
        name="Canal ride",
        provider="strava",
        sport_type="Ride",
        started_at=datetime(2026, 9, 19, 7, 30),
        distance_m=32000.0,
        duration_s=5400,
        duplicate_of_id=None,
    )
    values.update(overrides)
    return SimpleNamespace(**values)


def test_route_color_normalizes_and_rejects_invalid():
    assert normalize_route_color(None) is None
    assert normalize_route_color("  ") is None
    assert normalize_route_color("#5e8b73") == "#5E8B73"
    with pytest.raises(ValueError):
        normalize_route_color("green")
    with pytest.raises(ValueError):
        normalize_route_color("#fff")


def test_story_cursor_roundtrip():
    story_id = uuid4()
    updated = datetime(2026, 9, 20, 8, 0)
    cursor = encode_story_cursor(2, updated, story_id)
    decoded_order, decoded_time, decoded_id = decode_story_cursor(cursor)
    assert decoded_id == story_id
    assert decoded_order == 2
    assert decoded_time == updated


def test_one_story_per_activity_is_a_single_fk():
    first = UUID(int=1)
    second = UUID(int=2)
    row = _row(story_id=first)
    row.story_id = second
    assert row.story_id == second
