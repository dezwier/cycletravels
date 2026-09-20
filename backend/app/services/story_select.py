from __future__ import annotations

import base64
import json
from datetime import datetime, timezone
from typing import Optional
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


def encode_story_cursor(time_updated: Optional[datetime], story_id: UUID | str) -> str:
    payload = {
        "t": isoformat_utc(time_updated),
        "id": str(story_id),
    }
    raw = json.dumps(payload, separators=(",", ":")).encode("utf-8")
    return base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")


def decode_story_cursor(cursor: str) -> tuple[Optional[datetime], UUID]:
    padded = cursor + "=" * (-len(cursor) % 4)
    try:
        payload = json.loads(base64.urlsafe_b64decode(padded.encode("ascii")))
        raw_time = payload.get("t")
        time_updated = None
        if raw_time:
            parsed = datetime.fromisoformat(str(raw_time).replace("Z", "+00:00"))
            time_updated = naive_utc(parsed)
        return time_updated, UUID(str(payload["id"]))
    except (ValueError, TypeError, KeyError, json.JSONDecodeError) as exc:
        raise ValueError("Invalid cursor") from exc
