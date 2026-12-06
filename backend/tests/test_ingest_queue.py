from datetime import datetime, timedelta
from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

import pytest

from lfd_jobs.queue import run_job

from app.schemas.activity import IngestActivity, IngestPoint, IngestSample
from app.services.activity_import import _indexed_samples, _nearest_from_index
from app.services.ingest_queue import (
    IngestTooLarge,
    enqueue_ingest_batches,
    ingest_job,
    process_batch,
    touch_provider_sync,
)


def _activity(**overrides):
    data = dict(
        external_id="hk:1",
        name="Ride",
        started_at=datetime(2024, 6, 1, 8, 0),
        duration_s=60,
        points=[IngestPoint(lat=51.0, lng=4.0, time=datetime(2024, 6, 1, 8, 0))],
        hr_samples=[IngestSample(t=datetime(2024, 6, 1, 8, 0), value=140)],
    )
    data.update(overrides)
    return IngestActivity(**data)


def test_enqueue_stores_payload_without_importing(jobs):
    profile_id = uuid4()
    accepted = enqueue_ingest_batches(None, profile_id, "apple_health", [_activity()])
    assert accepted == 1
    [job] = jobs.find(subject=f"profile:{profile_id}:apple_health")
    assert job.kind == "ingest" and job.status == "pending"
    assert job.owner == str(profile_id)
    assert job.payload["activity"]["external_id"] == "hk:1"
    assert "hr_samples" in job.payload["activity"]


def test_enqueue_rejects_oversized_track():
    points = [
        IngestPoint(lat=51.0, lng=4.0, time=datetime(2024, 6, 1, 8, 0))
        for _ in range(801)
    ]
    with pytest.raises(IngestTooLarge):
        enqueue_ingest_batches(None, uuid4(), "apple_health", [_activity(points=points)])


def test_nearest_sample_uses_neighbors_only():
    start = datetime(2024, 6, 1, 8, 0)
    samples = {start + timedelta(seconds=index): float(index) for index in range(0, 100, 10)}
    index = _indexed_samples(samples)
    assert _nearest_from_index(index, start + timedelta(seconds=12)) == 10
    assert _nearest_from_index(index, start + timedelta(seconds=40)) == 40
    assert _nearest_from_index(index, start + timedelta(seconds=4)) == 0
    assert _nearest_from_index(index, start + timedelta(seconds=200)) is None


def test_process_batch_imports_then_marks_provider_synced(monkeypatch, jobs):
    calls = []

    def fake_import(db, **kwargs):
        calls.append(kwargs["payload"].external_id)
        return SimpleNamespace(status="imported")

    touched = []
    monkeypatch.setattr("app.services.ingest_queue.import_ingest_activity", fake_import)
    monkeypatch.setattr(
        "app.services.ingest_queue.touch_provider_sync",
        lambda db, profile_id, provider, running_job_id=None: touched.append(provider),
    )
    enqueue_ingest_batches(None, uuid4(), "apple_health", [_activity()])
    job = jobs.claim()
    run_job(jobs, lambda j: process_batch(MagicMock(), j), job)
    done = jobs.get(job.id)
    assert calls == ["hk:1"]
    assert done.status == "completed"
    assert done.result == {"imported": 1, "duplicate": 0, "failed": 0}
    assert "activity" not in done.payload  # the workout itself is not kept
    assert touched == ["apple_health"]


def test_failed_import_fails_the_job(monkeypatch, jobs):
    def broken(db, **kwargs):
        raise ValueError("bad track")

    monkeypatch.setattr("app.services.ingest_queue.import_ingest_activity", broken)
    monkeypatch.setattr("app.services.ingest_queue.touch_provider_sync", lambda *a, **k: None)
    enqueue_ingest_batches(None, uuid4(), "apple_health", [_activity()])
    job = jobs.claim()
    run_job(jobs, lambda j: process_batch(MagicMock(), j), job)
    done = jobs.get(job.id)
    assert done.status == "failed"
    assert "bad track" in done.error
    assert done.result == {"imported": 0, "duplicate": 0, "failed": 1}


def test_touch_provider_sync_waits_until_the_queue_drains(jobs):
    profile_id = uuid4()
    account = SimpleNamespace(last_synced_at=None)
    db = MagicMock()
    db.query.return_value.filter.return_value.first.return_value = account
    enqueue_ingest_batches(None, profile_id, "apple_health", [_activity(), _activity(external_id="hk:2")])
    running = jobs.claim()
    touch_provider_sync(db, profile_id, "apple_health", running_job_id=running.id)
    assert account.last_synced_at is None  # the other workout still waits

    jobs.complete(running)
    last = jobs.claim()
    touch_provider_sync(db, profile_id, "apple_health", running_job_id=last.id)
    assert account.last_synced_at is not None


def test_ingest_job_reports_running_progress(jobs):
    profile_id = uuid4()
    enqueue_ingest_batches(None, profile_id, "apple_health", [_activity()])
    done = jobs.claim()
    jobs.complete(done, {"imported": 1, "duplicate": 0, "failed": 0})
    enqueue_ingest_batches(None, profile_id, "apple_health", [_activity(external_id="hk:2")])
    job = ingest_job(None, profile_id, "apple_health")
    assert job is not None
    assert job.status == "running"
    assert job.discovered_count == 2
    assert job.imported_count == 1
    assert "Importing 1 of 2" in (job.message or "")
