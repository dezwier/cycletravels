"""Queue client-uploaded workouts so the API process does not import them."""

from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from typing import Optional
from uuid import UUID, uuid4

from sqlalchemy import text
from sqlalchemy.orm import Session, defer

from app.core.config import settings
from app.db.session import engine
from app.models.activity_ingest_batch import (
    OPEN_STATUSES,
    STATUS_COMPLETED,
    STATUS_FAILED,
    STATUS_PENDING,
    STATUS_RUNNING,
    ActivityIngestBatch,
)
from app.models.connected_account import ConnectedAccount
from app.schemas.activity import IngestActivity, SyncJobOut
from app.services.activity_import import import_ingest_activity
from app.services.sync_modes import provider_label

logger = logging.getLogger(__name__)

MAX_INGEST_ACTIVITIES = 8
MAX_INGEST_POINTS = 800
MAX_INGEST_SAMPLES = 800
_WAVE_GAP_S = 180


class IngestTooLarge(ValueError):
    pass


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
    rows = []
    now = _utcnow()
    for activity in activities:
        _reject_if_oversized(activity)
        rows.append(
            ActivityIngestBatch(
                id=uuid4(),
                profile_id=profile_id,
                provider=provider,
                status=STATUS_PENDING,
                payload=activity.model_dump(mode="json"),
                imported_count=0,
                duplicate_count=0,
                failed_count=0,
                created_at=now,
            )
        )
    for row in rows:
        db.add(row)
    db.commit()
    return len(rows)


def claim_next_batch(db: Session) -> Optional[ActivityIngestBatch]:
    if engine.dialect.name == "postgresql":
        row = db.execute(
            text(
                """
                SELECT id
                FROM activity_ingest_batch
                WHERE status = :pending
                ORDER BY created_at
                FOR UPDATE SKIP LOCKED
                LIMIT 1
                """
            ),
            {"pending": STATUS_PENDING},
        ).first()
        if row is None:
            return None
        batch = db.query(ActivityIngestBatch).filter(ActivityIngestBatch.id == row[0]).first()
    else:
        batch = (
            db.query(ActivityIngestBatch)
            .filter(ActivityIngestBatch.status == STATUS_PENDING)
            .order_by(ActivityIngestBatch.created_at)
            .first()
        )
    if batch is None:
        return None
    now = _utcnow()
    batch.status = STATUS_RUNNING
    batch.started_at = batch.started_at or now
    db.add(batch)
    db.commit()
    db.refresh(batch)
    return batch


def recover_stale_batches(db: Session) -> int:
    cutoff = _utcnow() - timedelta(minutes=settings.ACTIVITY_SYNC_STALE_MINUTES)
    stale = (
        db.query(ActivityIngestBatch)
        .filter(
            ActivityIngestBatch.status == STATUS_RUNNING,
            ActivityIngestBatch.started_at.isnot(None),
            ActivityIngestBatch.started_at < cutoff,
        )
        .all()
    )
    for batch in stale:
        batch.status = STATUS_PENDING
        batch.started_at = None
        db.add(batch)
    if stale:
        db.commit()
    return len(stale)


def process_batch(db: Session, batch: ActivityIngestBatch) -> None:
    batch_id = batch.id
    profile_id = batch.profile_id
    provider = batch.provider
    payload = batch.payload or {}
    outcome = "duplicate"
    error = None
    try:
        activity = IngestActivity.model_validate(payload)
        result = import_ingest_activity(
            db,
            profile_id=profile_id,
            provider=provider,
            payload=activity,
        )
        outcome = result.status
    except Exception as exc:
        logger.exception("Ingest batch %s failed", batch_id)
        db.rollback()
        outcome = "error"
        error = str(exc)[:500]
    row = db.query(ActivityIngestBatch).filter(ActivityIngestBatch.id == batch_id).first()
    if row is None:
        return
    row.payload = None
    row.finished_at = _utcnow()
    if outcome == "error":
        row.status = STATUS_FAILED
        row.failed_count = 1
        row.error_message = error or "Import failed"
    elif outcome in ("imported", "enriched"):
        row.status = STATUS_COMPLETED
        row.imported_count = 1
    else:
        row.status = STATUS_COMPLETED
        row.duplicate_count = 1
    db.add(row)
    db.commit()
    touch_provider_sync(db, profile_id, provider)


def touch_provider_sync(db: Session, profile_id: UUID, provider: str) -> None:
    open_count = (
        db.query(ActivityIngestBatch)
        .filter(
            ActivityIngestBatch.profile_id == profile_id,
            ActivityIngestBatch.provider == provider,
            ActivityIngestBatch.status.in_(OPEN_STATUSES),
        )
        .count()
    )
    if open_count:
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


def ingest_job(db: Session, profile_id: UUID, provider: str) -> Optional[SyncJobOut]:
    rows = (
        db.query(ActivityIngestBatch)
        .options(defer(ActivityIngestBatch.payload))
        .filter(
            ActivityIngestBatch.profile_id == profile_id,
            ActivityIngestBatch.provider == provider,
        )
        .order_by(ActivityIngestBatch.created_at.desc())
        .limit(500)
        .all()
    )
    if not rows:
        return None
    wave = _current_wave(rows)
    if not wave:
        return None
    open_rows = [row for row in wave if row.status in OPEN_STATUSES]
    imported = sum(row.imported_count or 0 for row in wave)
    duplicates = sum(row.duplicate_count or 0 for row in wave)
    failed = sum(row.failed_count or 0 for row in wave)
    discovered = len(wave)
    done = imported + duplicates + failed
    label = provider_label(provider)
    error = next((row.error_message for row in wave if row.error_message), None)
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
    newest = max(wave, key=lambda row: row.created_at or datetime.min)
    return SyncJobOut(
        id=newest.id,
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
        created_at=newest.created_at,
        updated_at=finished_at or newest.created_at,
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


def _current_wave(rows: list[ActivityIngestBatch]) -> list[ActivityIngestBatch]:
    ordered = sorted(rows, key=lambda row: row.created_at or datetime.min, reverse=True)
    if not ordered:
        return []
    wave = [ordered[0]]
    for older in ordered[1:]:
        newer = wave[-1]
        newer_at = newer.created_at or datetime.min
        older_at = older.created_at or datetime.min
        gap = (newer_at - older_at).total_seconds()
        if gap > _WAVE_GAP_S and older.status not in OPEN_STATUSES:
            break
        wave.append(older)
    return wave


def _newest_finished(rows: list[ActivityIngestBatch]) -> Optional[datetime]:
    times = [row.finished_at for row in rows if row.finished_at is not None]
    if not times:
        return None
    return max(times)
