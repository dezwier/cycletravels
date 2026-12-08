"""Background work on the shared lfd-jobs queue (learnfromdata shared/jobs/SPEC.md).

Every job's execution state (status, progress, result, error, attempts, lease, when it may
run again) lives only on its `lfd_jobs` row. Three kinds:

- `ingest`: one workout uploaded by the app (Apple Health, Health Connect). Subject
  `profile:<id>:<provider>`.
- `webhook`: one Strava webhook event. Subject `strava:<athlete id>`.
- `media`: one ride photo or video to compress (lfd_media.optimize). Subject `media:<id>`.
- `sync`: a provider account sync. Subject `profile:<id>:<provider>`; the payload holds the
  mode and the resumable cursor, the progress holds the counts and the message.

`SyncJob` is the view the sync runner and the API work with.
"""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any, Optional
from uuid import UUID

from lfd_jobs.queue import Job, JobQueue, jobs_table

from app.core.config import settings
from app.db.session import Base, engine

KIND_INGEST = "ingest"
KIND_WEBHOOK = "webhook"
KIND_SYNC = "sync"
KIND_MEDIA = "media"

queue = JobQueue(
    engine,
    lease_seconds=settings.ACTIVITY_SYNC_STALE_MINUTES * 60,
    retry_delay_seconds=30,
    keep_days=30,
)
LfdJobs = jobs_table(Base.metadata)  # so metadata (tests, Alembic) knows the table

COUNT_FIELDS = (
    "discovered_count",
    "imported_count",
    "skipped_duplicate_count",
    "skipped_non_cycling_count",
    "failed_count",
)


def profile_subject(profile_id: UUID | str, provider: str) -> str:
    return f"profile:{profile_id}:{provider}"


def naive_utc(value: Optional[datetime]) -> Optional[datetime]:
    if value is None:
        return None
    if value.tzinfo is not None:
        value = value.astimezone(timezone.utc).replace(tzinfo=None)
    return value


def aware_utc(value: Optional[datetime]) -> Optional[datetime]:
    if value is None:
        return None
    return value.replace(tzinfo=timezone.utc) if value.tzinfo is None else value


def _parse(value: Any) -> Optional[datetime]:
    if not value:
        return None
    if isinstance(value, datetime):
        return naive_utc(value)
    try:
        return naive_utc(datetime.fromisoformat(str(value).replace("Z", "+00:00")))
    except ValueError:
        return None


class SyncJob:
    """A `sync` job as the runner and the API see it (naive UTC times, app status names).

    Status: pending, running, cancelling (running, pause asked), cancelled (paused),
    completed, failed. The runner sets `outcome` to completed, cancelled, failed or
    rate_limited; the worker records it on the job row.
    """

    def __init__(self, job: Job) -> None:
        self.job = job
        payload = job.payload or {}
        progress = job.progress or {}
        self.id = UUID(job.id)
        self.profile_id = UUID(str(payload["profile_id"]))
        self.provider = str(payload["provider"])
        self.mode = payload.get("mode")
        self.cursor = dict(payload.get("cursor") or {})
        self.priority = job.priority
        self.cancel_requested = job.cancel_requested
        for name in COUNT_FIELDS:
            setattr(self, name, int(progress.get(name) or 0))
        self.message = progress.get("message")
        self.error_message = job.error
        self.status = job.status
        if job.status == "running" and job.cancel_requested:
            self.status = "cancelling"
        until = _parse(progress.get("rate_limited_until"))
        self.rate_limited_until = until if job.status == "pending" else None
        self.created_at = naive_utc(job.created_at)
        self.updated_at = naive_utc(job.updated_at)
        self.finished_at = naive_utc(job.finished_at)
        self.outcome: Optional[str] = None

    def payload(self) -> dict:
        return {
            "profile_id": str(self.profile_id),
            "provider": self.provider,
            "mode": self.mode,
            "cursor": self.cursor,
        }

    def progress(self) -> dict:
        out: dict[str, Any] = {name: getattr(self, name) for name in COUNT_FIELDS}
        out["message"] = self.message
        if self.rate_limited_until is not None:
            out["rate_limited_until"] = self.rate_limited_until.isoformat()
        return out


def sync_view(job: Optional[Job]) -> Optional[SyncJob]:
    return SyncJob(job) if job is not None else None


def enqueue_media_compression(media_id: UUID | str) -> None:
    """Queue the `media` job that swaps a stored ride video (or old photo) for a small one."""
    queue.enqueue(KIND_MEDIA, {"media_id": str(media_id)}, subject=f"media:{media_id}", max_attempts=2)
