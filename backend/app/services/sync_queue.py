from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional
from uuid import UUID, uuid4

from sqlalchemy import or_, text
from sqlalchemy.orm import Session

from app.core.config import settings
from app.db.session import engine
from app.models.activity_sync_job import (
    ACTIVE_STATUSES,
    STATUS_CANCELLED,
    STATUS_CANCELLING,
    STATUS_FAILED,
    STATUS_PENDING,
    STATUS_RUNNING,
    ActivitySyncJob,
)
from app.models.connected_account import ConnectedAccount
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

TERMINAL_STATUSES = (STATUS_CANCELLED, STATUS_FAILED, "completed")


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
) -> ActivitySyncJob:
    if mode not in VALID_MODES:
        mode = MODE_DELTA
    existing = (
        db.query(ActivitySyncJob)
        .filter(
            ActivitySyncJob.profile_id == profile_id,
            ActivitySyncJob.provider == provider,
            ActivitySyncJob.status.in_(ACTIVE_STATUSES),
        )
        .order_by(ActivitySyncJob.created_at.desc())
        .first()
    )
    if existing:
        return _coalesce(db, existing, mode=mode, external_id=external_id, priority=priority)

    paused = (
        db.query(ActivitySyncJob)
        .filter(
            ActivitySyncJob.profile_id == profile_id,
            ActivitySyncJob.provider == provider,
            ActivitySyncJob.status == STATUS_CANCELLED,
        )
        .order_by(ActivitySyncJob.created_at.desc())
        .first()
    )
    if paused and paused.cursor and mode != MODE_BACKFILL:
        paused.status = STATUS_PENDING
        paused.cancel_requested = False
        paused.finished_at = None
        paused.worker_id = None
        paused.error_message = None
        paused.rate_limited_until = None
        paused.priority = max(paused.priority or 0, priority)
        paused.mode = stronger_mode(paused.mode, mode)
        paused.updated_at = _utcnow()
        if external_id:
            _append_event_id(paused, external_id)
        db.add(paused)
        db.commit()
        db.refresh(paused)
        return paused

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

    job = ActivitySyncJob(
        id=uuid4(),
        profile_id=profile_id,
        provider=provider,
        status=STATUS_PENDING,
        mode=mode,
        priority=priority,
        message=_initial_message(provider, mode),
        cancel_requested=False,
        cursor=cursor,
        created_at=_utcnow(),
        updated_at=_utcnow(),
    )
    db.add(job)
    db.commit()
    db.refresh(job)
    return job


def enqueue_connected_checks(
    db: Session,
    profile_id: UUID,
    *,
    priority: int,
    force: bool = False,
) -> list[ActivitySyncJob]:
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
        jobs.append(
            enqueue_sync(
                db,
                profile_id,
                account.provider,
                mode=mode,
                priority=priority,
                force=force,
            )
        )
    return jobs


def enqueue_stale_checks(db: Session) -> int:
    from app.services.providers import OAUTH_PROVIDERS

    cutoff = _utcnow() - timedelta(hours=settings.ACTIVITY_SYNC_SWEEP_HOURS)
    accounts = (
        db.query(ConnectedAccount)
        .filter(ConnectedAccount.provider.in_(OAUTH_PROVIDERS))
        .all()
    )
    created = 0
    for account in accounts:
        checked = last_check_at(account)
        if checked is not None and checked > cutoff:
            continue
        active = (
            db.query(ActivitySyncJob)
            .filter(
                ActivitySyncJob.profile_id == account.profile_id,
                ActivitySyncJob.provider == account.provider,
                ActivitySyncJob.status.in_(ACTIVE_STATUSES),
            )
            .first()
        )
        if active:
            continue
        enqueue_sync(
            db,
            account.profile_id,
            account.provider,
            mode=MODE_CHECK,
            priority=PRIORITY_SWEEP,
        )
        created += 1
    return created


def request_cancel(db: Session, profile_id: UUID, provider: str) -> Optional[ActivitySyncJob]:
    job = (
        db.query(ActivitySyncJob)
        .filter(
            ActivitySyncJob.profile_id == profile_id,
            ActivitySyncJob.provider == provider,
            ActivitySyncJob.status.in_(ACTIVE_STATUSES),
        )
        .order_by(ActivitySyncJob.created_at.desc())
        .first()
    )
    if not job:
        return None
    job.cancel_requested = True
    if job.status == STATUS_PENDING:
        job.status = STATUS_CANCELLED
        job.finished_at = _utcnow()
        job.message = "Paused"
    else:
        job.status = STATUS_CANCELLING
        job.message = "Pausing"
    job.updated_at = _utcnow()
    db.add(job)
    db.commit()
    db.refresh(job)
    return job


def latest_jobs_by_provider(db: Session, profile_id: UUID) -> dict[str, ActivitySyncJob]:
    jobs = (
        db.query(ActivitySyncJob)
        .filter(ActivitySyncJob.profile_id == profile_id)
        .order_by(ActivitySyncJob.created_at.desc())
        .all()
    )
    latest: dict[str, ActivitySyncJob] = {}
    for job in jobs:
        if job.provider not in latest:
            latest[job.provider] = job
    return latest


def get_job(db: Session, job_id: UUID) -> Optional[ActivitySyncJob]:
    return db.query(ActivitySyncJob).filter(ActivitySyncJob.id == job_id).first()


def recover_stale_jobs(db: Session) -> int:
    cutoff = _utcnow() - timedelta(minutes=settings.ACTIVITY_SYNC_STALE_MINUTES)
    stale = (
        db.query(ActivitySyncJob)
        .filter(
            ActivitySyncJob.status.in_((STATUS_RUNNING, STATUS_CANCELLING)),
            ActivitySyncJob.updated_at < cutoff,
        )
        .all()
    )
    now = _utcnow()
    recovered = 0
    for job in stale:
        if job.rate_limited_until and job.rate_limited_until > now:
            continue
        if job.cancel_requested:
            job.status = STATUS_CANCELLED
            job.finished_at = now
            job.message = "Paused"
        else:
            job.status = STATUS_PENDING
        job.worker_id = None
        job.updated_at = now
        db.add(job)
        recovered += 1
    if recovered:
        db.commit()
    return recovered


def claim_next_job(db: Session, worker_id: str) -> Optional[ActivitySyncJob]:
    now = _utcnow()
    if engine.dialect.name == "postgresql":
        row = db.execute(
            text(
                """
                SELECT id
                FROM activity_sync_job
                WHERE status = :pending
                  AND (rate_limited_until IS NULL OR rate_limited_until <= :now)
                ORDER BY priority DESC, created_at
                FOR UPDATE SKIP LOCKED
                LIMIT 1
                """
            ),
            {"pending": STATUS_PENDING, "now": now},
        ).first()
        if row is None:
            return None
        job = db.query(ActivitySyncJob).filter(ActivitySyncJob.id == row[0]).first()
    else:
        job = (
            db.query(ActivitySyncJob)
            .filter(
                ActivitySyncJob.status == STATUS_PENDING,
                or_(
                    ActivitySyncJob.rate_limited_until.is_(None),
                    ActivitySyncJob.rate_limited_until <= now,
                ),
            )
            .order_by(ActivitySyncJob.priority.desc(), ActivitySyncJob.created_at)
            .first()
        )
    if job is None:
        return None
    job.status = STATUS_RUNNING
    job.worker_id = worker_id
    job.started_at = job.started_at or now
    job.attempts = (job.attempts or 0) + 1
    job.updated_at = now
    db.add(job)
    db.commit()
    db.refresh(job)
    return job


def touch_job(db: Session, job: ActivitySyncJob, message: Optional[str] = None) -> None:
    job.updated_at = _utcnow()
    if message:
        job.message = message
    db.add(job)
    db.commit()
    db.refresh(job)


def job_to_dict(job: ActivitySyncJob) -> dict:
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


def progress_message(job: ActivitySyncJob) -> str:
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
    db: Session,
    job: ActivitySyncJob,
    *,
    mode: str,
    external_id: Optional[str],
    priority: int,
) -> ActivitySyncJob:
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
    job.updated_at = _utcnow()
    db.add(job)
    db.commit()
    db.refresh(job)
    return job


def _append_event_id(job: ActivitySyncJob, external_id: str) -> None:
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
