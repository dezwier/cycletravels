"""The worker loop: ingest first, then webhook events, then sync jobs."""

import os
from types import SimpleNamespace

from lfd_jobs import run_worker

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "sqlite://")  # the worker module opens no connection

from app.workers import activity_sync_worker as w


def test_steps_run_in_priority_order(monkeypatch):
    done = []
    batches = [SimpleNamespace(id=1, provider="strava", profile_id="p")]
    jobs = [SimpleNamespace(id=2, provider="strava", profile_id="p")]
    monkeypatch.setattr(w, "claim_next_batch", lambda db: batches.pop() if batches else None)
    monkeypatch.setattr(w, "process_batch", lambda db, b: done.append(("ingest", b.id)))
    monkeypatch.setattr(w, "claim_next_event", lambda db: None)
    monkeypatch.setattr(w, "claim_next_job", lambda db, worker: jobs.pop() if jobs else None)
    monkeypatch.setattr(w, "process_job", lambda db, j: done.append(("sync", j.id)))
    monkeypatch.setattr(w, "SessionLocal", lambda: SimpleNamespace(close=lambda: None))
    steps = [w._with_db(w.ingest_step), w._with_db(w.webhook_step), w._with_db(w.sync_step)]
    run_worker(steps, idle_seconds=0, max_loops=3)
    assert done == [("ingest", 1), ("sync", 2)]
