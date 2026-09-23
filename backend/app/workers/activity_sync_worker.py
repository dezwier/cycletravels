from __future__ import annotations

import logging
import os
import socket
import time
from uuid import uuid4

from app.core.config import settings
from app.db.session import SessionLocal
from app.services.ingest_queue import claim_next_batch, process_batch, recover_stale_batches
from app.services.sync_queue import claim_next_job, enqueue_stale_checks, recover_stale_jobs
from app.services.sync_runner import process_job
from app.services.webhook_inbox import claim_next_event, process_event

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("activity_sync_worker")

_SWEEP_EVERY_S = 60.0


def _worker_id() -> str:
    return f"{socket.gethostname()}:{os.getpid()}:{uuid4().hex[:8]}"


def run_forever() -> None:
    worker_id = _worker_id()
    logger.info("activity_sync_worker started id=%s", worker_id)
    last_sweep = 0.0
    while True:
        db = SessionLocal()
        try:
            recover_stale_jobs(db)
            recover_stale_batches(db)
            now = time.time()
            if now - last_sweep >= _SWEEP_EVERY_S:
                created = enqueue_stale_checks(db)
                if created:
                    logger.info("enqueued %s stale account checks", created)
                last_sweep = now
            batch = claim_next_batch(db)
            if batch is not None:
                logger.info(
                    "claimed ingest=%s provider=%s profile=%s",
                    batch.id,
                    batch.provider,
                    batch.profile_id,
                )
                process_batch(db, batch)
                continue
            event = claim_next_event(db)
            if event is not None:
                logger.info(
                    "claimed event=%s provider=%s aspect=%s object=%s",
                    event.id,
                    event.provider,
                    event.aspect_type,
                    event.object_id,
                )
                process_event(db, event)
                continue
            job = claim_next_job(db, worker_id)
            if job is None:
                time.sleep(settings.ACTIVITY_SYNC_POLL_INTERVAL_S)
                continue
            logger.info("claimed job=%s provider=%s profile=%s", job.id, job.provider, job.profile_id)
            process_job(db, job)
        except Exception:
            logger.exception("worker loop error")
            time.sleep(settings.ACTIVITY_SYNC_POLL_INTERVAL_S)
        finally:
            db.close()


if __name__ == "__main__":
    run_forever()
