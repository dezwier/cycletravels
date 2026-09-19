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
    return {
        "type": "Feature",
        "id": str(row.id),
        "properties": {
            "id": str(row.id),
            "name": row.name,
            "provider": row.provider,
            "sport_type": row.sport_type,
            "started_at": isoformat_utc(row.started_at),
            "created_at": isoformat_utc(row.created_at),
            "distance_m": row.distance_m,
            "duration_s": row.duration_s,
            "elevation_m": row.elevation_m,
        },
        "geometry": row.geometry_simplified,
    }


def feature_collection(rows: list[Any]) -> dict:
    return {
        "type": "FeatureCollection",
        "features": [activity_to_map_feature(row) for row in rows],
    }
