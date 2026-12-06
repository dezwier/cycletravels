from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional
from uuid import UUID

from lfd_jobs.queue import ACTIVE, Job
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.core.config import settings
from app.models.connected_account import ConnectedAccount
from app.services.job_queue import KIND_SYNC, SyncJob, profile_subject, queue, sync_view
from app.services.sync_modes import (
    MODE_BACKFILL,
    MODE_CHECK,
    MODE_DELTA,
    MODE_EVENT,
    PRIORITY_SWEEP,
    VALID_MODES,
    provider_label,
    stronger_mode,
)
from app.services.sync_watermark import last_check_at, needs_backfill, parse_dt

STATUS_PENDING = "pending"
SYNC_MAX_ATTEMPTS = 5  # crashed or lost workers; rate-limit waits do not count


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def enqueue_sync(
    db: Session,
    profile_id: UUID,
    provider: str,
    *,
    mode: str = MODE_DELTA,
    external_id: Optional[str] = None,
    priority: int = PRIORITY_SWEEP,
    force: bool = False,
) -> SyncJob:
    """One sync per account at a time: a request joins the active job (stronger mode, higher
    priority, the event's ride added), resumes a paused one, or starts a new job."""
    if mode not in VALID_MODES:
        mode = MODE_DELTA
    subject = profile_subject(profile_id, provider)
    joined = _join_active(subject, mode=mode, external_id=external_id, priority=priority)
    if joined is not None:
        return joined

    paused = sync_view(_latest(subject, statuses=("cancelled",)))
    if paused is not None and paused.cursor and mode != MODE_BACKFILL:
        paused.mode = stronger_mode(paused.mode, mode)
        paused.cursor["mode"] = paused.mode
        if external_id:
            _append_event_id(paused, external_id)
        paused.message = None
        paused.rate_limited_until = None
        return _insert(subject, paused.payload(), paused.progress(), max(paused.priority or 0, priority))

    account = (
        db.query(ConnectedAccount)
        .filter(
            ConnectedAccount.profile_id == profile_id,
            ConnectedAccount.provider == provider,
        )
        .first()
    )
    if account is not None and needs_backfill(account) and mode != MODE_EVENT:
        mode = MODE_BACKFILL

    cursor: dict = {"mode": mode}
    if mode == MODE_CHECK:
        cursor["phase"] = "check"
    if mode == MODE_EVENT and external_id:
        cursor["phase"] = "import"
        cursor["ids"] = [{"external_id": external_id}]
        cursor["index"] = 0
    if force:
        cursor["force"] = True
    payload = {"profile_id": str(profile_id), "provider": provider, "mode": mode, "cursor": cursor}
    return _insert(subject, payload, {"message": _initial_message(provider, mode)}, priority)


def _insert(subject: str, payload: dict, progress: dict, priority: int) -> SyncJob:
    job_id = queue.enqueue(
        KIND_SYNC,
        payload,
        subject=subject,
        owner=payload["profile_id"],
        priority=priority,
        dedupe_key=subject,
        max_attempts=SYNC_MAX_ATTEMPTS,
        progress=progress,
    )
    job = sync_view(queue.get(job_id))
    assert job is not None
    return job


def _join_active(subject: str, *, mode: str, external_id: Optional[str], priority: int) -> Optional[SyncJob]:
    t = queue.table
    with queue.engine.begin() as c:
        row = c.execute(
            select(t)
            .where(t.c.subject == subject, t.c.kind == KIND_SYNC, t.c.status.in_(ACTIVE))
            .order_by(t.c.created_at.desc())
            .limit(1)
            .with_for_update()
        ).mappings().first()
        if row is None:
            return None
        job = SyncJob(Job.from_row(row))
        _coalesce(job, mode=mode, external_id=external_id, priority=priority)
        c.execute(
            update(t)
            .where(t.c.id == str(job.id))
            .values(payload=job.payload(), priority=job.priority, updated_at=datetime.now(timezone.utc))
        )
    return job


def _latest(subject: str, *, statuses=None) -> Optional[Job]:
    found = queue.find(subject=subject, kinds=[KIND_SYNC], statuses=statuses, limit=1)
    return found[0] if found else None


def enqueue_connected_checks(
    db: Session,
    profile_id: UUID,
    *,
    priority: int,
    force: bool = False,
) -> list[SyncJob]:
    from app.services.providers import OAUTH_PROVIDERS

    accounts = (
        db.query(ConnectedAccount)
        .filter(
            ConnectedAccount.profile_id == profile_id,
            ConnectedAccount.provider.in_(OAUTH_PROVIDERS),
        )
        .all()
    )
    jobs = []
    for account in accounts:
        mode = MODE_BACKFILL if needs_backfill(account) else MODE_CHECK
        jobs.append(enqueue_sync(db, profile_id, account.provider, mode=mode, priority=priority, force=force))
    return jobs


def enqueue_stale_checks(db: Session) -> int:
    from app.services.providers import OAUTH_PROVIDERS

    cutoff = _utcnow() - timedelta(hours=settings.ACTIVITY_SYNC_SWEEP_HOURS)
    accounts = db.query(ConnectedAccount).filter(ConnectedAccount.provider.in_(OAUTH_PROVIDERS)).all()
    created = 0
    for account in accounts:
        checked = last_check_at(account)
        if checked is not None and checked > cutoff:
            continue
        if _latest(profile_subject(account.profile_id, account.provider), statuses=ACTIVE) is not None:
            continue
        enqueue_sync(db, account.profile_id, account.provider, mode=MODE_CHECK, priority=PRIORITY_SWEEP)
        created += 1
    return created


def request_cancel(db: Session, profile_id: UUID, provider: str) -> Optional[SyncJob]:
    """Pause: a waiting job stops at once, a running one at its next checkpoint."""
    active = _latest(profile_subject(profile_id, provider), statuses=ACTIVE)
    if active is None:
        return None
    return sync_view(queue.cancel(active.id))


def latest_jobs_by_provider(db: Session, profile_id: UUID) -> dict[str, SyncJob]:
    latest: dict[str, SyncJob] = {}
    for job in queue.find(owner=str(profile_id), kinds=[KIND_SYNC], limit=200):
        view = SyncJob(job)
        if view.provider not in latest:
            latest[view.provider] = view
    return latest


def get_job(db: Session, job_id: UUID) -> Optional[SyncJob]:
    job = queue.get(str(job_id))
    return sync_view(job) if job is not None and job.kind == KIND_SYNC else None


def job_to_dict(job: SyncJob) -> dict:
    cursor = job.cursor or {}
    phase = cursor.get("phase")
    mode = job.mode or cursor.get("mode")
    remaining = None
    if phase == "import":
        ids = cursor.get("ids") or []
        index = int(cursor.get("index") or 0)
        remaining = max(0, len(ids) - index)
    elif job.discovered_count:
        remaining = max(
            0,
            job.discovered_count
            - job.imported_count
            - job.skipped_duplicate_count
            - job.failed_count,
        )
    return {
        "id": str(job.id),
        "provider": job.provider,
        "status": job.status,
        "mode": mode,
        "phase": phase,
        "message": job.message or progress_message(job),
        "cancel_requested": job.cancel_requested,
        "discovered_count": job.discovered_count,
        "imported_count": job.imported_count,
        "skipped_duplicate_count": job.skipped_duplicate_count,
        "skipped_non_cycling_count": job.skipped_non_cycling_count,
        "failed_count": job.failed_count,
        "remaining_count": remaining,
        "rate_limited_until": _iso(job.rate_limited_until),
        "rate_limit_kind": (cursor.get("rate_limit") or {}).get("kind"),
        "error_message": job.error_message,
        "created_at": _iso(job.created_at),
        "updated_at": _iso(job.updated_at),
        "finished_at": _iso(job.finished_at),
    }


def progress_message(job: SyncJob) -> str:
    cursor = job.cursor or {}
    mode = job.mode or cursor.get("mode") or MODE_DELTA
    phase = cursor.get("phase")
    label = provider_label(job.provider)
    until = job.rate_limited_until
    if until is not None and until > _utcnow():
        clock = until.strftime("%H:%M")
        kind = (cursor.get("rate_limit") or {}).get("kind")
        if kind == "daily":
            return f"Waiting for {label}'s daily limit · resumes {clock}"
        return f"Waiting for {label}'s 15-minute limit · resumes {clock}"
    if job.status == "cancelling":
        return "Pausing"
    if job.status == "cancelled":
        return "Paused"
    if job.status == "failed":
        err = (job.error_message or "").strip()
        return err or f"Failed · reconnect {label}"
    if job.status == "completed":
        if job.imported_count:
            return f"Imported {job.imported_count} from {label}"
        return f"Up to date · last synced {_relative(job.finished_at or job.updated_at)}"
    if phase == "check":
        return f"Checking {label} for new rides"
    if phase == "discover":
        seen = job.discovered_count
        if seen:
            return f"Looking through {label} history · {seen} rides seen"
        return f"Checking {label} for new rides"
    if phase == "import":
        ids = cursor.get("ids") or []
        index = int(cursor.get("index") or 0)
        total = len(ids)
        if total:
            return f"Importing {min(index + 1, total)} of {total} from {label}"
        return f"Importing from {label}"
    if phase == "enrich":
        return "Matching with rides you already have"
    if mode == MODE_CHECK:
        return f"Checking {label} for new rides"
    if job.status == STATUS_PENDING:
        return f"Waiting to sync {label}"
    return f"Syncing {label}"


def _initial_message(provider: str, mode: str) -> str:
    label = provider_label(provider)
    if mode == MODE_CHECK:
        return f"Checking {label} for new rides"
    if mode == MODE_BACKFILL:
        return f"Importing your {label} history"
    if mode == MODE_EVENT:
        return f"Importing a new {label} ride"
    return f"Syncing {label}"


def _coalesce(
    job: SyncJob,
    *,
    mode: str,
    external_id: Optional[str],
    priority: int,
) -> SyncJob:
    job.priority = max(job.priority or 0, priority)
    job.mode = stronger_mode(job.mode, mode)
    cursor = dict(job.cursor or {})
    cursor["mode"] = job.mode
    job.cursor = cursor
    if external_id:
        _append_event_id(job, external_id)
    if job.mode != MODE_CHECK and cursor.get("phase") == "check":
        cursor = dict(job.cursor or {})
        cursor["phase"] = "discover"
        job.cursor = cursor
    return job


def _append_event_id(job: SyncJob, external_id: str) -> None:
    cursor = dict(job.cursor or {})
    ids = list(cursor.get("ids") or [])
    if any(str(item.get("external_id")) == str(external_id) for item in ids):
        job.cursor = cursor
        return
    ids.append({"external_id": str(external_id)})
    cursor["ids"] = ids
    if cursor.get("phase") not in ("import", "discover"):
        cursor["phase"] = "import"
        cursor["index"] = cursor.get("index") or 0
    job.cursor = cursor


def _relative(value) -> str:
    when = parse_dt(value) or value
    if when is None:
        return "just now"
    if getattr(when, "tzinfo", None):
        when = when.replace(tzinfo=None)
    delta = _utcnow() - when
    minutes = int(delta.total_seconds() // 60)
    if minutes < 2:
        return "just now"
    if minutes < 60:
        return f"{minutes} minutes ago"
    hours = minutes // 60
    if hours < 48:
        return f"{hours} hour{'s' if hours != 1 else ''} ago"
    days = hours // 24
    return f"{days} day{'s' if days != 1 else ''} ago"


def _iso(value) -> Optional[str]:
    if value is None:
        return None
    if getattr(value, "tzinfo", None) is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.isoformat().replace("+00:00", "Z")
