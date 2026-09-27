from __future__ import annotations

from datetime import datetime, timezone
from typing import Any, Optional


def naive_utc(value: datetime) -> datetime:
    if value.tzinfo is not None:
        return value.astimezone(timezone.utc).replace(tzinfo=None)
    return value


def isoformat_utc(value: Optional[datetime]) -> Optional[str]:
    if value is None:
        return None
    return naive_utc(value).isoformat() + "Z"


def activity_to_map_feature(row: Any) -> dict:
    story = getattr(row, "story", None)
    route_color = getattr(story, "route_color", None) if story is not None else None
    properties = {
        "id": str(row.id),
        "name": row.name,
        "provider": row.provider,
        "sport_type": row.sport_type,
        "started_at": isoformat_utc(row.started_at),
        "created_at": isoformat_utc(row.created_at),
        "distance_m": row.distance_m,
        "duration_s": row.duration_s,
        "elapsed_s": getattr(row, "elapsed_s", None),
        "elevation_m": row.elevation_m,
    }
    story_id = getattr(row, "story_id", None)
    if story_id is not None:
        properties["story_id"] = str(story_id)
    if story is not None:
        title = getattr(story, "title", None)
        if isinstance(title, str) and title.strip():
            properties["story_title"] = title.strip()
    if route_color:
        properties["route_color"] = route_color
    return {
        "type": "Feature",
        "id": str(row.id),
        "properties": properties,
        "geometry": row.geometry_simplified,
    }


def feature_collection(rows: list[Any]) -> dict:
    return {
        "type": "FeatureCollection",
        "features": [activity_to_map_feature(row) for row in rows],
    }
