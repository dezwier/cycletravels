import os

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
    """The shared job queue, used by every module: on Postgres when TEST_DATABASE_URL is set
    (CI, learnfromdata shared/ci), else on an in-memory SQLite database."""
    import importlib

    url = os.environ.get("TEST_DATABASE_URL", "").replace("postgres://", "postgresql://", 1)
    if url:
        engine = create_engine(url)
    else:
        engine = create_engine("sqlite://", poolclass=StaticPool, connect_args={"check_same_thread": False})
    queue = JobQueue(engine, lease_seconds=600, retry_delay_seconds=30)
    queue.table.metadata.drop_all(engine)
    queue.table.metadata.create_all(engine)
    for name in MODULES:
        monkeypatch.setattr(importlib.import_module(name), "queue", queue)
    yield queue
    engine.dispose()
