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


def _cover_kind_url(cover: Any) -> tuple[str, str] | None:
    if cover is None:
        return None
    if isinstance(cover, dict):
        kind = cover.get("kind")
        url = cover.get("url")
        filename = cover.get("filename")
    else:
        kind = getattr(cover, "kind", None)
        url = getattr(cover, "url", None)
        filename = getattr(cover, "filename", None)
    if isinstance(kind, str) and kind and isinstance(url, str) and url:
        return kind, url
    if not isinstance(kind, str) or not kind:
        return None
    if not isinstance(filename, str) or not filename:
        return None
    return kind, f"/api/v1/activities/media/files/{filename}"


def activity_to_map_feature(row: Any, cover: Any = None) -> dict:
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
    media = _cover_kind_url(
        cover if cover is not None else getattr(row, "cover_media", None)
    )
    if media:
        properties["media_kind"] = media[0]
        properties["media_url"] = media[1]
    return {
        "type": "Feature",
        "id": str(row.id),
        "properties": properties,
        "geometry": row.geometry_simplified,
    }


def feature_collection(rows: list[Any], covers: dict | None = None) -> dict:
    covers = covers or {}
    return {
        "type": "FeatureCollection",
        "features": [
            activity_to_map_feature(row, cover=covers.get(getattr(row, "id", None)))
            for row in rows
        ],
    }
