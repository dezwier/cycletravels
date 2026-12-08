"""Activity sync worker: imports, webhook events and account syncs, one at a time.

Runs as the Railway `worker` service. The jobs are rows of the shared lfd-jobs queue
(`lfd_jobs`, see learnfromdata shared/jobs/SPEC.md); the loop is its worker: steps in
priority order (uploaded workouts, then webhook events, then ride videos to compress, then account syncs), housekeeping
sweeps (jobs of a vanished worker go back to the queue, old finished jobs are purged), errors
logged, a clean stop on deploys. The scheduled jobs (app/crons/crons.yaml) run on the cron service.
"""

from __future__ import annotations

import logging
from contextlib import contextmanager
from typing import Callable, Iterator
from uuid import UUID

from lfd_jobs import Sweep, run_worker
from lfd_jobs.queue import Cancelled, Job, JobFailed, Retry, queue_step
from sqlalchemy.orm import Session

from app.core.config import settings
from app.db.session import SessionLocal
from app.services.activity_media import compress_stored_media
from app.services.ingest_queue import process_batch
from app.services.job_queue import KIND_INGEST, KIND_MEDIA, KIND_SYNC, KIND_WEBHOOK, SyncJob, aware_utc, queue
from app.services.media import get_media
from app.services.sync_queue import enqueue_stale_checks
from app.services.sync_runner import process_job
from app.services.webhook_inbox import EVENT_FAILED, event_from_job, process_event

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("activity_sync_worker")


@contextmanager
def _db() -> Iterator[Session]:
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def _with_db(fn: Callable[[Session], object]) -> Callable[[], object]:
    def run() -> object:
        with _db() as db:
            return fn(db)

    return run


def handle_ingest(job: Job) -> dict:
    logger.info("ingest job=%s subject=%s", job.id, job.subject)
    with _db() as db:
        return process_batch(db, job)


def handle_webhook(job: Job) -> dict:
    event = event_from_job(job)
    logger.info("webhook job=%s aspect=%s object=%s", job.id, event.aspect_type, event.object_id)
    with _db() as db:
        process_event(db, event)
    if event.status == EVENT_FAILED:
        raise JobFailed(event.error_message or "Webhook event failed")
    return {"processed": True}


def handle_sync(job: Job) -> dict:
    """Run a sync job and record how it ended: done, paused, waiting for a rate limit, failed."""
    view = SyncJob(job)
    logger.info("sync job=%s provider=%s profile=%s", job.id, view.provider, view.profile_id)
    with _db() as db:
        process_job(db, view)
    progress = view.progress()
    if view.outcome == "failed":
        raise JobFailed(view.error_message or "Sync failed", progress=progress)
    queue.progress(job, progress, payload=view.payload())
    if view.outcome == "cancelled":
        raise Cancelled()
    if view.outcome == "rate_limited":
        raise Retry(
            view.error_message or "Rate limited",
            at=aware_utc(view.rate_limited_until),
            progress=progress,
            code="RATE_LIMITED",
        )
    return {"imported": view.imported_count}


def handle_media(job: Job) -> dict:
    """Swap a stored ride video (or old photo) for its compressed version."""
    media_id = UUID(str((job.payload or {})["media_id"]))
    logger.info("media job=%s media=%s", job.id, media_id)
    with _db() as db:
        result = compress_stored_media(db, media_id, get_media())
    logger.info("media job=%s %s", job.id, result)
    return result


HANDLERS = {
    KIND_INGEST: handle_ingest,
    KIND_WEBHOOK: handle_webhook,
    KIND_MEDIA: handle_media,
    KIND_SYNC: handle_sync,
}


def stale_checks(db: Session) -> None:
    created = enqueue_stale_checks(db)
    if created:
        logger.info("enqueued %s stale account checks", created)


def steps() -> list[Callable[[], bool]]:
    return [queue_step(queue, {kind: HANDLERS[kind]}) for kind in (KIND_INGEST, KIND_WEBHOOK, KIND_MEDIA, KIND_SYNC)]


def run_forever() -> None:
    run_worker(
        steps(),
        sweeps=[
            Sweep(60, queue.requeue_stale, "stale jobs"),
            Sweep(3600, queue.purge, "purge"),
            Sweep(60, _with_db(stale_checks), "stale checks"),
        ],
        idle_seconds=settings.ACTIVITY_SYNC_POLL_INTERVAL_S,
        name="activity_sync_worker",
    )


if __name__ == "__main__":
    run_forever()
