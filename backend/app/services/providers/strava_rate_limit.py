from __future__ import annotations

import json
from datetime import datetime, timedelta, timezone
from typing import Optional

from app.services.providers.base import RateLimitError

SHORT_KIND = "short"
DAILY_KIND = "daily"


def as_utc(now: Optional[datetime] = None) -> datetime:
    value = now or datetime.now(timezone.utc)
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def naive_utc(value: datetime) -> datetime:
    return as_utc(value).replace(tzinfo=None)


def next_short_reset(now: Optional[datetime] = None) -> datetime:
    """Next :00 / :15 / :30 / :45 UTC boundary, strictly in the future."""
    current = as_utc(now)
    remainder = current.minute % 15
    boundary = current.replace(minute=current.minute - remainder, second=0, microsecond=0)
    if current >= boundary:
        boundary = boundary + timedelta(minutes=15)
    return boundary + timedelta(seconds=5)


def next_daily_reset(now: Optional[datetime] = None) -> datetime:
    """Next midnight UTC, strictly in the future."""
    current = as_utc(now)
    midnight = current.replace(hour=0, minute=0, second=0, microsecond=0)
    if current >= midnight:
        midnight = midnight + timedelta(days=1)
    return midnight + timedelta(seconds=5)


def _ints(header: Optional[str]) -> list[int]:
    if not header:
        return []
    try:
        return [int(part.strip()) for part in header.split(",") if part.strip()]
    except ValueError:
        return []


def parse_usage_and_limit(headers: dict) -> tuple[list[int], list[int]]:
    """Return (usage, limit) preferring read-rate headers when present."""
    lower = {str(key).lower(): value for key, value in headers.items()}
    usage = _ints(lower.get("x-readratelimit-usage") or lower.get("x-ratelimit-usage"))
    limit = _ints(lower.get("x-readratelimit-limit") or lower.get("x-ratelimit-limit"))
    return usage, limit


def classify_limit(usage: list[int], limit: list[int]) -> Optional[str]:
    short_used, daily_used = (usage + [0, 0])[:2]
    short_lim, daily_lim = (limit + [0, 0])[:2]
    daily_hit = bool(daily_lim and daily_used >= daily_lim)
    short_hit = bool(short_lim and short_used >= short_lim)
    if daily_hit:
        return DAILY_KIND
    if short_hit:
        return SHORT_KIND
    return None


def _message_from_body(body: Optional[str]) -> Optional[str]:
    if not body:
        return None
    try:
        payload = json.loads(body)
    except (TypeError, json.JSONDecodeError):
        text = body.strip()
        return text[:300] if text else None
    if isinstance(payload, dict):
        message = payload.get("message") or payload.get("error")
        if isinstance(message, str) and message.strip():
            return message.strip()
    return None


def rate_limit_error(
    *,
    status_code: int,
    headers: dict,
    body: Optional[str] = None,
    now: Optional[datetime] = None,
) -> Optional[RateLimitError]:
    usage, limit = parse_usage_and_limit(headers)
    kind = classify_limit(usage, limit)
    is_429 = status_code == 429
    if not is_429 and kind is None:
        return None
    if kind is None:
        kind = SHORT_KIND
    retry_at = next_daily_reset(now) if kind == DAILY_KIND else next_short_reset(now)
    api_message = _message_from_body(body)
    if kind == DAILY_KIND:
        message = (
            api_message
            or "Strava daily limit reached. It resets at midnight UTC."
        )
    else:
        message = (
            api_message
            or "Strava 15-minute limit reached. It resets at :00, :15, :30 and :45."
        )
    if is_429 and api_message and "rate limit" not in message.lower():
        message = f"Strava 429: {message}"
    return RateLimitError(naive_utc(retry_at), message=message, kind=kind)
