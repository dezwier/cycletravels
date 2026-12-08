from __future__ import annotations

from datetime import datetime, timezone
from types import SimpleNamespace

from lfd_jobs.queue import Job
from sqlalchemy.orm import Session

from app.models.connected_account import ConnectedAccount
from app.services.activity_merge import unlink_provider_activity
from app.services.job_queue import KIND_WEBHOOK, queue
from app.services.providers import get_provider
from app.services.providers.base import ProviderAuthError
from app.services.sync_modes import MODE_EVENT, PRIORITY_EVENT
from app.services.sync_queue import enqueue_sync
from app.services.sync_runner import fresh_access_token

EVENT_PENDING = "pending"
EVENT_PROCESSED = "processed"
EVENT_FAILED = "failed"

ASPECT_CREATE = "create"
ASPECT_UPDATE = "update"
ASPECT_DELETE = "delete"


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def record_strava_event(db: Session, payload: dict) -> str:
    """Queue a Strava webhook event for the worker; returns the job id."""
    owner = str(payload.get("owner_id") or "")
    return queue.enqueue(
        KIND_WEBHOOK,
        {
            "provider": "strava",
            "external_user_id": owner,
            "object_type": str(payload.get("object_type") or "activity"),
            "object_id": str(payload.get("object_id") or ""),
            "aspect_type": str(payload.get("aspect_type") or ASPECT_CREATE),
            "payload": payload,
        },
        subject=f"strava:{owner}",
    )


def event_from_job(job: Job) -> SimpleNamespace:
    data = job.payload or {}
    return SimpleNamespace(
        id=job.id,
        provider=data.get("provider") or "strava",
        external_user_id=data.get("external_user_id") or "",
        object_type=data.get("object_type") or "activity",
        object_id=data.get("object_id") or "",
        aspect_type=data.get("aspect_type") or ASPECT_CREATE,
        payload=data.get("payload") or {},
        status=EVENT_PENDING,
        processed_at=None,
        error_message=None,
    )


def process_event(db: Session, event: SimpleNamespace) -> None:
    """Handle one event; its outcome is set on the event (the job, not a row), which the
    worker turns into the job's result. The handlers commit their own changes."""
    try:
        _process_event_inner(db, event)
        event.status = EVENT_PROCESSED
        event.processed_at = _utcnow()
        event.error_message = None
    except Exception as exc:
        db.rollback()
        event.status = EVENT_FAILED
        event.processed_at = _utcnow()
        event.error_message = str(exc)[:2000]


def _process_event_inner(db: Session, event: SimpleNamespace) -> None:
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
        if (updates.get("authorized") == "false" or updates.get("authorized") is False) \
                and _access_revoked(db, account):
            db.delete(account)
            db.commit()
        return
    if event.object_type != "activity":
        return
    if event.aspect_type == ASPECT_DELETE:
        if _activity_gone(db, account, event.object_id):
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


# Strava does not sign webhook events and athlete ids are public, so anyone can post one.
# Creates and updates only queue a sync, which reads from Strava itself; a delete or a
# deauthorization counts only when Strava confirms it with the rider's own token.


def _activity_gone(db: Session, account: ConnectedAccount, external_id: str) -> bool:
    provider = get_provider("strava")
    try:
        provider.get_activity(fresh_access_token(db, account, provider), external_id)
    except ValueError:  # 404: Strava no longer has it (activity:read_all sees private rides too)
        return True
    except ProviderAuthError:  # can't ask: keep the ride
        return False
    return False


def _access_revoked(db: Session, account: ConnectedAccount) -> bool:
    provider = get_provider("strava")
    try:
        provider.athlete(fresh_access_token(db, account, provider))
    except ProviderAuthError:
        return True
    return False
