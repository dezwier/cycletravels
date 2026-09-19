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

TERMINAL_STATUSES = (STATUS_CANCELLED, STATUS_FAILED, "completed")


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def enqueue_sync(db: Session, profile_id: UUID, provider: str) -> ActivitySyncJob:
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
        return existing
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
    if paused and paused.cursor:
        paused.status = STATUS_PENDING
        paused.cancel_requested = False
        paused.finished_at = None
        paused.worker_id = None
        paused.error_message = None
        paused.rate_limited_until = None
        paused.updated_at = _utcnow()
        db.add(paused)
        db.commit()
        db.refresh(paused)
        return paused
    job = ActivitySyncJob(
        id=uuid4(),
        profile_id=profile_id,
        provider=provider,
        status=STATUS_PENDING,
        cancel_requested=False,
        cursor=None,
        created_at=_utcnow(),
        updated_at=_utcnow(),
    )
    db.add(job)
    db.commit()
    db.refresh(job)
    return job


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
    else:
        job.status = STATUS_CANCELLING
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
                ORDER BY created_at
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
            .order_by(ActivitySyncJob.created_at)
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


def touch_job(db: Session, job: ActivitySyncJob) -> None:
    job.updated_at = _utcnow()
    db.add(job)
    db.commit()
    db.refresh(job)


def job_to_dict(job: ActivitySyncJob) -> dict:
    cursor = job.cursor or {}
    phase = cursor.get("phase")
    remaining = None
    if phase == "discover":
        remaining = None
    elif phase == "import":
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
        "phase": phase,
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


def _iso(value) -> Optional[str]:
    if value is None:
        return None
    if getattr(value, "tzinfo", None) is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.isoformat().replace("+00:00", "Z")
