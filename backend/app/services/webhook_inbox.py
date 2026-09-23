from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional
from uuid import uuid4

from sqlalchemy import text
from sqlalchemy.orm import Session

from app.db.session import engine
from app.models.connected_account import ConnectedAccount
from app.models.provider_event import (
    EVENT_FAILED,
    EVENT_PENDING,
    EVENT_PROCESSED,
    ProviderEvent,
)
from app.services.activity_merge import unlink_provider_activity
from app.services.sync_modes import MODE_EVENT, PRIORITY_EVENT
from app.services.sync_queue import enqueue_sync

ASPECT_CREATE = "create"
ASPECT_UPDATE = "update"
ASPECT_DELETE = "delete"


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def record_strava_event(db: Session, payload: dict) -> ProviderEvent:
    event = ProviderEvent(
        id=uuid4(),
        provider="strava",
        external_user_id=str(payload.get("owner_id") or ""),
        object_type=str(payload.get("object_type") or "activity"),
        object_id=str(payload.get("object_id") or ""),
        aspect_type=str(payload.get("aspect_type") or ASPECT_CREATE),
        status=EVENT_PENDING,
        payload=payload,
        created_at=_utcnow(),
    )
    db.add(event)
    db.commit()
    db.refresh(event)
    return event


def claim_next_event(db: Session) -> Optional[ProviderEvent]:
    if engine.dialect.name == "postgresql":
        row = db.execute(
            text(
                """
                SELECT id
                FROM provider_event
                WHERE status = :pending
                ORDER BY created_at
                FOR UPDATE SKIP LOCKED
                LIMIT 1
                """
            ),
            {"pending": EVENT_PENDING},
        ).first()
        if row is None:
            return None
        event = db.query(ProviderEvent).filter(ProviderEvent.id == row[0]).first()
    else:
        event = (
            db.query(ProviderEvent)
            .filter(ProviderEvent.status == EVENT_PENDING)
            .order_by(ProviderEvent.created_at)
            .first()
        )
    return event


def process_event(db: Session, event: ProviderEvent) -> None:
    try:
        _process_event_inner(db, event)
        event.status = EVENT_PROCESSED
        event.processed_at = _utcnow()
        event.error_message = None
        db.add(event)
        db.commit()
    except Exception as exc:
        event.status = EVENT_FAILED
        event.processed_at = _utcnow()
        event.error_message = str(exc)[:2000]
        db.add(event)
        db.commit()


def _process_event_inner(db: Session, event: ProviderEvent) -> None:
    if event.provider != "strava":
        return
    account = (
        db.query(ConnectedAccount)
        .filter(
            ConnectedAccount.provider == "strava",
            ConnectedAccount.external_user_id == event.external_user_id,
        )
        .first()
    )
    if account is None:
        return
    if event.object_type == "athlete" and event.aspect_type == "update":
        updates = (event.payload or {}).get("updates") or {}
        if updates.get("authorized") == "false" or updates.get("authorized") is False:
            db.delete(account)
            db.commit()
        return
    if event.object_type != "activity":
        return
    if event.aspect_type == ASPECT_DELETE:
        unlink_provider_activity(db, account.profile_id, "strava", event.object_id)
        return
    enqueue_sync(
        db,
        account.profile_id,
        "strava",
        mode=MODE_EVENT,
        external_id=event.object_id,
        priority=PRIORITY_EVENT,
        force=True,
    )
