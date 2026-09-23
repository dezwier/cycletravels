from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional

from app.core.config import settings
from app.models.connected_account import ConnectedAccount


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def parse_dt(value) -> Optional[datetime]:
    if value is None:
        return None
    if isinstance(value, datetime):
        return value.replace(tzinfo=None) if value.tzinfo else value
    if not isinstance(value, str) or not value:
        return None
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00")).replace(tzinfo=None)
    except ValueError:
        return None


def watermark(account: ConnectedAccount) -> dict:
    data = dict(account.cursor or {})
    return data


def last_check_at(account: ConnectedAccount) -> Optional[datetime]:
    return parse_dt(watermark(account).get("last_check_at")) or account.last_synced_at


def in_check_cooldown(account: ConnectedAccount, *, force: bool = False) -> bool:
    if force:
        return False
    checked = last_check_at(account)
    if checked is None:
        return False
    minutes = settings.ACTIVITY_SYNC_CHECK_COOLDOWN_MINUTES
    return checked > _utcnow() - timedelta(minutes=minutes)


def needs_backfill(account: ConnectedAccount) -> bool:
    data = watermark(account)
    if data.get("backfill_complete"):
        return False
    return account.last_synced_at is None


def touch_check(account: ConnectedAccount) -> dict:
    data = watermark(account)
    data["last_check_at"] = _utcnow().isoformat()
    account.cursor = data
    return data


def update_watermark(
    account: ConnectedAccount,
    *,
    newest_external_id: Optional[str] = None,
    newest_started_at: Optional[datetime] = None,
    backfill_complete: Optional[bool] = None,
) -> dict:
    data = watermark(account)
    data["last_check_at"] = _utcnow().isoformat()
    if newest_external_id:
        previous = parse_dt(data.get("newest_started_at"))
        incoming = newest_started_at
        if incoming is None or previous is None or incoming >= previous:
            data["newest_external_id"] = newest_external_id
            if incoming is not None:
                data["newest_started_at"] = incoming.isoformat()
    if backfill_complete is not None:
        data["backfill_complete"] = backfill_complete
    account.cursor = data
    account.last_synced_at = _utcnow()
    return data


def after_epoch(account: ConnectedAccount) -> Optional[int]:
    started = parse_dt(watermark(account).get("newest_started_at"))
    if started is None:
        return None
    if started.tzinfo is None:
        started = started.replace(tzinfo=timezone.utc)
    return int(started.timestamp())
