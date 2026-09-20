from __future__ import annotations

import base64
import json
from datetime import datetime, timezone
from typing import Any, Iterable, Optional
from uuid import UUID

DEFAULT_STORY_LIMIT = 20
MAX_STORY_LIMIT = 100


def naive_utc(value: datetime) -> datetime:
    if value.tzinfo is not None:
        return value.astimezone(timezone.utc).replace(tzinfo=None)
    return value


def isoformat_utc(value: Optional[datetime]) -> Optional[str]:
    if value is None:
        return None
    return naive_utc(value).isoformat() + "Z"


def clamp_story_limit(limit: Optional[int]) -> int:
    if limit is None:
        return DEFAULT_STORY_LIMIT
    return max(1, min(int(limit), MAX_STORY_LIMIT))


def encode_story_cursor(
    sort_order: Optional[int],
    last_activity_at: Optional[datetime],
    story_id: UUID | str,
) -> str:
    payload = {
        "so": sort_order,
        "t": isoformat_utc(last_activity_at),
        "id": str(story_id),
    }
    raw = json.dumps(payload, separators=(",", ":")).encode("utf-8")
    return base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")


def decode_story_cursor(
    cursor: str,
) -> tuple[Optional[int], Optional[datetime], UUID]:
    padded = cursor + "=" * (-len(cursor) % 4)
    try:
        payload = json.loads(base64.urlsafe_b64decode(padded.encode("ascii")))
        raw_order = payload.get("so")
        sort_order = None if raw_order is None else int(raw_order)
        raw_time = payload.get("t")
        last_activity_at = None
        if raw_time:
            parsed = datetime.fromisoformat(str(raw_time).replace("Z", "+00:00"))
            last_activity_at = naive_utc(parsed)
        return sort_order, last_activity_at, UUID(str(payload["id"]))
    except (ValueError, TypeError, KeyError, json.JSONDecodeError) as exc:
        raise ValueError("Invalid cursor") from exc


def story_list_sort_key(
    sort_order: Optional[int],
    last_activity_at: Optional[datetime],
    story_id: UUID | str,
) -> tuple:
    """Ascending key matching sort_order ASC NULLS LAST, last_activity DESC NULLS LAST, id DESC."""
    so_bucket = 0 if sort_order is not None else 1
    so_value = int(sort_order) if sort_order is not None else 0
    activity = naive_utc(last_activity_at) if last_activity_at is not None else None
    act_bucket = 0 if activity is not None else 1
    act_score = -activity.timestamp() if activity is not None else 0.0
    return (
        so_bucket,
        so_value,
        act_bucket,
        act_score,
        -UUID(str(story_id)).int,
    )


def story_comes_after_cursor(
    sort_order: Optional[int],
    last_activity_at: Optional[datetime],
    story_id: UUID | str,
    cursor: str,
) -> bool:
    cursor_order, cursor_activity, cursor_id = decode_story_cursor(cursor)
    return story_list_sort_key(
        sort_order, last_activity_at, story_id
    ) > story_list_sort_key(cursor_order, cursor_activity, cursor_id)


def ranked_story_ids(
    ids: list[UUID], existing: set[UUID]
) -> list[tuple[UUID, int]]:
    unique = list(dict.fromkeys(ids))
    if len(unique) != len(ids):
        raise ValueError("Duplicate story ids")
    if set(unique) != existing:
        raise ValueError("ids must be a permutation of existing stories")
    return [(story_id, index) for index, story_id in enumerate(unique)]


def story_preview_from_geometries(
    geometries: Iterable[Any],
    *,
    preview_polylines,
) -> list[list[list[float]]]:
    lines: list[list[list[float]]] = []
    for geometry in geometries:
        for line in preview_polylines(geometry):
            if line:
                lines.append(line)
    return lines
