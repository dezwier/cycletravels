"""Queue client-uploaded workouts so the API process does not import them."""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional
from uuid import UUID

from lfd_jobs.queue import ACTIVE, Job, JobFailed
from sqlalchemy.orm import Session

from app.models.connected_account import ConnectedAccount
from app.schemas.activity import IngestActivity, SyncJobOut
from app.services.activity_import import import_ingest_activity
from app.services.job_queue import KIND_INGEST, naive_utc, profile_subject, queue
from app.services.sync_modes import provider_label

logger = logging.getLogger(__name__)

MAX_INGEST_ACTIVITIES = 8
MAX_INGEST_POINTS = 800
MAX_INGEST_SAMPLES = 800
_WAVE_GAP_S = 180


class IngestTooLarge(ValueError):
    pass


STATUS_RUNNING = "running"
STATUS_COMPLETED = "completed"
STATUS_FAILED = "failed"
_MIN = datetime.min.replace(tzinfo=timezone.utc)


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def enqueue_ingest_batches(
    db: Session,
    profile_id: UUID,
    provider: str,
    activities: list[IngestActivity],
) -> int:
    if len(activities) > MAX_INGEST_ACTIVITIES:
        raise IngestTooLarge(f"At most {MAX_INGEST_ACTIVITIES} workouts per upload")
    for activity in activities:
        _reject_if_oversized(activity)
    subject = profile_subject(profile_id, provider)
    with queue.engine.begin() as conn:  # the whole upload, or none of it
        for activity in activities:
            queue.enqueue(
                KIND_INGEST,
                {"profile_id": str(profile_id), "provider": provider, "activity": activity.model_dump(mode="json")},
                subject=subject,
                owner=str(profile_id),
                conn=conn,
            )
    return len(activities)


def process_batch(db: Session, job: Job) -> dict:
    """Import one uploaded workout. Returns the counts; raises JobFailed when it failed."""
    data = job.payload or {}
    profile_id = UUID(str(data["profile_id"]))
    provider = str(data["provider"])
    outcome = "duplicate"
    error = None
    try:
        activity = IngestActivity.model_validate(data.get("activity") or {})
        result = import_ingest_activity(db, profile_id=profile_id, provider=provider, payload=activity)
        outcome = result.status
    except Exception as exc:
        logger.exception("Ingest job %s failed", job.id)
        db.rollback()
        outcome = "error"
        error = str(exc)[:500]
    # The workout is imported (or failed); keep only its id on the job row.
    external_id = ((data.get("activity") or {}).get("external_id"))
    if job.lease_token:
        queue.progress(job, payload={"profile_id": str(profile_id), "provider": provider, "external_id": external_id})
    touch_provider_sync(db, profile_id, provider, running_job_id=job.id)
    if outcome == "error":
        raise JobFailed(error or "Import failed", result={"imported": 0, "duplicate": 0, "failed": 1})
    if outcome in ("imported", "enriched"):
        return {"imported": 1, "duplicate": 0, "failed": 0}
    return {"imported": 0, "duplicate": 1, "failed": 0}


def touch_provider_sync(db: Session, profile_id: UUID, provider: str, *, running_job_id: Optional[str] = None) -> None:
    """Once the last uploaded workout of a provider is done, stamp the account as synced."""
    open_jobs = queue.find(
        subject=profile_subject(profile_id, provider), kinds=[KIND_INGEST], statuses=ACTIVE, limit=2
    )
    if any(job.id != running_job_id for job in open_jobs):
        return
    account = (
        db.query(ConnectedAccount)
        .filter(
            ConnectedAccount.profile_id == profile_id,
            ConnectedAccount.provider == provider,
        )
        .first()
    )
    if account is None:
        return
    account.last_synced_at = _utcnow()
    db.add(account)
    db.commit()


def _counts(job: Job) -> tuple[int, int, int]:
    result = job.result if isinstance(job.result, dict) else {}
    return int(result.get("imported") or 0), int(result.get("duplicate") or 0), int(result.get("failed") or 0)


def ingest_job(db: Session, profile_id: UUID, provider: str) -> Optional[SyncJobOut]:
    rows = queue.find(subject=profile_subject(profile_id, provider), kinds=[KIND_INGEST], limit=500)
    if not rows:
        return None
    wave = _current_wave(rows)
    if not wave:
        return None
    open_rows = [row for row in wave if row.status in ACTIVE]
    imported = sum(_counts(row)[0] for row in wave)
    duplicates = sum(_counts(row)[1] for row in wave)
    failed = sum(_counts(row)[2] for row in wave)
    discovered = len(wave)
    done = imported + duplicates + failed
    label = provider_label(provider)
    error = next((row.error for row in wave if row.error), None)
    if open_rows:
        status = STATUS_RUNNING
        message = f"Importing {done} of {discovered} from {label}"
        finished_at = None
    elif failed and not imported and not duplicates:
        status = STATUS_FAILED
        message = error or f"{label} import failed"
        finished_at = _newest_finished(wave)
    elif imported or duplicates:
        status = STATUS_COMPLETED
        message = f"Imported {imported} · {duplicates} duplicates merged"
        finished_at = _newest_finished(wave)
    else:
        status = STATUS_COMPLETED
        message = "Up to date · last synced just now"
        finished_at = _newest_finished(wave)
    newest = max(wave, key=lambda row: row.created_at or _MIN)
    created = naive_utc(newest.created_at)
    return SyncJobOut(
        id=UUID(newest.id),
        provider=provider,
        status=status,
        mode="delta",
        phase="import" if open_rows else "done",
        message=message,
        discovered_count=discovered,
        imported_count=imported,
        skipped_duplicate_count=duplicates,
        failed_count=failed,
        remaining_count=max(0, discovered - done),
        error_message=error if status == STATUS_FAILED else None,
        created_at=created,
        updated_at=finished_at or created,
        finished_at=finished_at,
    )


def _reject_if_oversized(activity: IngestActivity) -> None:
    if len(activity.points) > MAX_INGEST_POINTS:
        raise IngestTooLarge(
            f"Workout {activity.external_id} has too many track points"
        )
    if len(activity.hr_samples) > MAX_INGEST_SAMPLES or len(activity.power_samples) > MAX_INGEST_SAMPLES:
        raise IngestTooLarge(
            f"Workout {activity.external_id} has too many sensor samples"
        )


def _current_wave(rows: list[Job]) -> list[Job]:
    ordered = sorted(rows, key=lambda row: row.created_at or _MIN, reverse=True)
    if not ordered:
        return []
    wave = [ordered[0]]
    for older in ordered[1:]:
        newer = wave[-1]
        newer_at = newer.created_at or _MIN
        older_at = older.created_at or _MIN
        gap = (newer_at - older_at).total_seconds()
        if gap > _WAVE_GAP_S and older.status not in ACTIVE:
            break
        wave.append(older)
    return wave


def _newest_finished(rows: list[Job]) -> Optional[datetime]:
    times = [row.finished_at for row in rows if row.finished_at is not None]
    if not times:
        return None
    return naive_utc(max(times))
