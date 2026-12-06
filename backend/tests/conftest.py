import pytest
from lfd_jobs.queue import JobQueue
from sqlalchemy import create_engine
from sqlalchemy.pool import StaticPool

MODULES = (
    "app.services.job_queue",
    "app.services.sync_queue",
    "app.services.sync_runner",
    "app.services.ingest_queue",
    "app.services.webhook_inbox",
    "app.workers.activity_sync_worker",
)


@pytest.fixture
def jobs(monkeypatch):
    """The shared job queue on an in-memory SQLite database, used by every module."""
    import importlib

    engine = create_engine("sqlite://", poolclass=StaticPool, connect_args={"check_same_thread": False})
    queue = JobQueue(engine, lease_seconds=600, retry_delay_seconds=30)
    queue.table.metadata.create_all(engine)
    for name in MODULES:
        monkeypatch.setattr(importlib.import_module(name), "queue", queue)
    return queue
