"""The worker: uploaded workouts first, then webhook events, then account syncs."""

import os
from types import SimpleNamespace
from uuid import uuid4

from lfd_jobs import run_worker
from lfd_jobs.queue import queue_step

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "sqlite://")  # the worker module opens no connection

from app.services.sync_queue import enqueue_sync, progress_message, request_cancel
from app.workers import activity_sync_worker as w


def _payload(profile_id, provider="strava"):
    return {"profile_id": str(profile_id), "provider": provider, "mode": "delta", "cursor": {"mode": "delta"}}


def test_steps_run_in_priority_order(jobs, monkeypatch):
    done = []
    jobs.enqueue("sync", _payload(uuid4()), priority=99)
    jobs.enqueue("ingest", {"profile_id": str(uuid4()), "provider": "apple_health"})
    handlers = {
        "ingest": lambda job: done.append("ingest"),
        "webhook": lambda job: done.append("webhook"),
        "sync": lambda job: done.append("sync"),
    }
    steps = [queue_step(jobs, {kind: handlers[kind]}) for kind in ("ingest", "webhook", "sync")]
    run_worker(steps, idle_seconds=0, max_loops=3)
    assert done == ["ingest", "sync"]


def _db(account=None):
    query = SimpleNamespace(filter=lambda *a: SimpleNamespace(first=lambda: account, all=lambda: []))
    return SimpleNamespace(query=lambda *a: query, close=lambda: None, commit=lambda: None, rollback=lambda: None)


def test_enqueue_joins_the_active_sync(jobs):
    profile_id = uuid4()
    first = enqueue_sync(_db(), profile_id, "strava", mode="check")
    again = enqueue_sync(_db(), profile_id, "strava", mode="event", external_id="55", priority=15)
    assert again.id == first.id
    assert again.mode == "event"
    assert again.priority == 15
    assert again.cursor["ids"] == [{"external_id": "55"}]
    assert len(jobs.find(subject=f"profile:{profile_id}:strava")) == 1


def test_pause_waiting_sync_stops_at_once_running_one_at_checkpoint(jobs):
    waiting = uuid4()
    enqueue_sync(_db(), waiting, "strava", mode="delta")
    assert request_cancel(_db(), waiting, "strava").status == "cancelled"

    running = uuid4()
    enqueue_sync(_db(), running, "strava", mode="delta")
    jobs.claim()
    paused = request_cancel(_db(), running, "strava")
    assert paused.status == "cancelling"
    assert paused.cancel_requested is True
    assert request_cancel(_db(), uuid4(), "strava") is None


def test_handle_sync_records_each_outcome(jobs, monkeypatch):
    from datetime import datetime, timedelta

    profile_id = uuid4()
    outcomes = iter(["rate_limited", "cancelled"])

    def fake_process(db, job):
        job.outcome = next(outcomes)
        job.imported_count += 1
        if job.outcome == "rate_limited":
            job.rate_limited_until = datetime.utcnow() + timedelta(minutes=15)
            job.error_message = "Strava 429"

    monkeypatch.setattr(w, "process_job", fake_process)
    monkeypatch.setattr(w, "SessionLocal", lambda: _db())
    enqueue_sync(_db(), profile_id, "strava", mode="delta")

    assert queue_step(jobs, {"sync": w.handle_sync})()
    [job] = jobs.find(subject=f"profile:{profile_id}:strava")
    assert job.status == "pending" and job.error_code == "RATE_LIMITED"
    assert job.attempts == 0  # waiting for a rate limit uses no attempt
    view = w.SyncJob(job)
    assert view.rate_limited_until is not None
    assert "15-minute limit" in progress_message(view)
    assert view.imported_count == 1

    from sqlalchemy import update  # the wait is over

    with jobs.engine.begin() as c:
        c.execute(update(jobs.table).values(run_after=datetime(2000, 1, 1)))
    assert queue_step(jobs, {"sync": w.handle_sync})()
    job = jobs.get(job.id)
    assert job.status == "cancelled"
    assert job.progress["imported_count"] == 2
    resumed = enqueue_sync(_db(), profile_id, "strava", mode="delta")
    assert resumed.id != w.SyncJob(job).id
    assert resumed.imported_count == 2  # a paused sync resumes where it stopped


def test_runner_checkpoint_saves_progress_and_sees_the_pause(jobs):
    from app.services.sync_runner import _should_stop

    profile_id = uuid4()
    enqueue_sync(_db(), profile_id, "strava", mode="delta")
    view = w.SyncJob(jobs.claim())
    view.imported_count = 4
    view.cursor = {"mode": "delta", "phase": "import", "ids": [], "index": 4}
    assert _should_stop(_db(), view) is False
    saved = jobs.get(str(view.id))
    assert saved.progress["imported_count"] == 4
    assert saved.payload["cursor"]["index"] == 4

    request_cancel(_db(), profile_id, "strava")
    assert _should_stop(_db(), view) is True
    assert view.outcome == "cancelled"
