"""Activity sync worker: imports, webhook events and account syncs, one at a time.

Runs as the Railway `activity-sync` service. The loop is the shared lfd-jobs worker (see
learnfromdata shared/jobs/SPEC.md): steps in priority order (ingest batches, then webhook
events, then sync jobs), housekeeping sweeps, errors logged, a clean stop on deploys.
"""

from __future__ import annotations

import logging
import os
import socket
from contextlib import contextmanager
from typing import Callable, Iterator
from uuid import uuid4

from lfd_jobs import Sweep, run_worker
from sqlalchemy.orm import Session

from app.core.config import settings
from app.db.session import SessionLocal
from app.services.ingest_queue import claim_next_batch, process_batch, recover_stale_batches
from app.services.sync_queue import claim_next_job, enqueue_stale_checks, recover_stale_jobs
from app.services.sync_runner import process_job
from app.services.webhook_inbox import claim_next_event, process_event

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("activity_sync_worker")

WORKER_ID = f"{socket.gethostname()}:{os.getpid()}:{uuid4().hex[:8]}"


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


def ingest_step(db: Session) -> bool:
    batch = claim_next_batch(db)
    if batch is None:
        return False
    logger.info("claimed ingest=%s provider=%s profile=%s", batch.id, batch.provider, batch.profile_id)
    process_batch(db, batch)
    return True


def webhook_step(db: Session) -> bool:
    event = claim_next_event(db)
    if event is None:
        return False
    logger.info("claimed event=%s provider=%s aspect=%s object=%s", event.id, event.provider, event.aspect_type, event.object_id)
    process_event(db, event)
    return True


def sync_step(db: Session) -> bool:
    job = claim_next_job(db, WORKER_ID)
    if job is None:
        return False
    logger.info("claimed job=%s provider=%s profile=%s", job.id, job.provider, job.profile_id)
    process_job(db, job)
    return True


def recover_stale(db: Session) -> None:
    recover_stale_jobs(db)
    recover_stale_batches(db)


def stale_checks(db: Session) -> None:
    created = enqueue_stale_checks(db)
    if created:
        logger.info("enqueued %s stale account checks", created)


def run_forever() -> None:
    run_worker(
        [_with_db(ingest_step), _with_db(webhook_step), _with_db(sync_step)],
        sweeps=[Sweep(30, _with_db(recover_stale), "recover"), Sweep(60, _with_db(stale_checks), "stale checks")],
        idle_seconds=settings.ACTIVITY_SYNC_POLL_INTERVAL_S,
        name=f"activity_sync_worker {WORKER_ID}",
    )


if __name__ == "__main__":
    run_forever()
