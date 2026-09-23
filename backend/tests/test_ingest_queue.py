from datetime import datetime, timedelta
from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

import pytest

from app.models.activity_ingest_batch import ActivityIngestBatch, STATUS_PENDING
from app.models.connected_account import ConnectedAccount
from app.schemas.activity import IngestActivity, IngestPoint, IngestSample
from app.services.activity_import import _indexed_samples, _nearest_from_index
from app.services.ingest_queue import (
    IngestTooLarge,
    enqueue_ingest_batches,
    ingest_job,
    process_batch,
    touch_provider_sync,
)


class _FakeDb:
    def __init__(self):
        self.rows = []
        self.commits = 0

    def add(self, row):
        self.rows.append(row)

    def commit(self):
        self.commits += 1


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


def test_enqueue_stores_payload_without_importing():
    db = _FakeDb()
    accepted = enqueue_ingest_batches(db, uuid4(), "apple_health", [_activity()])
    assert accepted == 1
    assert db.commits == 1
    row = db.rows[0]
    assert row.status == STATUS_PENDING
    assert row.payload["external_id"] == "hk:1"
    assert "hr_samples" in row.payload


def test_enqueue_rejects_oversized_track():
    points = [
        IngestPoint(lat=51.0, lng=4.0, time=datetime(2024, 6, 1, 8, 0))
        for _ in range(801)
    ]
    with pytest.raises(IngestTooLarge):
        enqueue_ingest_batches(_FakeDb(), uuid4(), "apple_health", [_activity(points=points)])


def test_nearest_sample_uses_neighbors_only():
    start = datetime(2024, 6, 1, 8, 0)
    samples = {start + timedelta(seconds=index): float(index) for index in range(0, 100, 10)}
    index = _indexed_samples(samples)
    assert _nearest_from_index(index, start + timedelta(seconds=12)) == 10
    assert _nearest_from_index(index, start + timedelta(seconds=40)) == 40
    assert _nearest_from_index(index, start + timedelta(seconds=4)) == 0
    assert _nearest_from_index(index, start + timedelta(seconds=200)) is None


def test_process_batch_imports_then_marks_provider_synced(monkeypatch):
    calls = []

    def fake_import(db, **kwargs):
        calls.append(kwargs["payload"].external_id)
        return SimpleNamespace(status="imported")

    touched = []
    monkeypatch.setattr("app.services.ingest_queue.import_ingest_activity", fake_import)
    monkeypatch.setattr(
        "app.services.ingest_queue.touch_provider_sync",
        lambda db, profile_id, provider: touched.append(provider),
    )
    batch = ActivityIngestBatch(
        id=uuid4(),
        profile_id=uuid4(),
        provider="apple_health",
        status="running",
        payload=_activity().model_dump(mode="json"),
        imported_count=0,
        duplicate_count=0,
        failed_count=0,
        created_at=datetime(2024, 6, 1, 8, 0),
    )
    db = MagicMock()
    db.query.return_value.filter.return_value.first.return_value = batch
    process_batch(db, batch)
    assert calls == ["hk:1"]
    assert batch.status == "completed"
    assert batch.imported_count == 1
    assert batch.payload is None
    assert touched == ["apple_health"]


def test_touch_provider_sync_waits_until_the_queue_drains():
    profile_id = uuid4()
    account = SimpleNamespace(last_synced_at=None)

    def query(model):
        result = MagicMock()
        if model is ActivityIngestBatch:
            result.filter.return_value.count.return_value = 2
        elif model is ConnectedAccount:
            result.filter.return_value.first.return_value = account
        return result

    db = MagicMock()
    db.query.side_effect = query
    touch_provider_sync(db, profile_id, "apple_health")
    assert account.last_synced_at is None

    def idle(model):
        result = MagicMock()
        if model is ActivityIngestBatch:
            result.filter.return_value.count.return_value = 0
        elif model is ConnectedAccount:
            result.filter.return_value.first.return_value = account
        return result

    db.query.side_effect = idle
    touch_provider_sync(db, profile_id, "apple_health")
    assert account.last_synced_at is not None


def test_ingest_job_reports_running_progress():
    profile_id = uuid4()
    now = datetime(2024, 6, 1, 8, 0)
    done = ActivityIngestBatch(
        id=uuid4(),
        profile_id=profile_id,
        provider="apple_health",
        status="completed",
        imported_count=1,
        duplicate_count=0,
        failed_count=0,
        created_at=now,
        finished_at=now,
    )
    waiting = ActivityIngestBatch(
        id=uuid4(),
        profile_id=profile_id,
        provider="apple_health",
        status="pending",
        imported_count=0,
        duplicate_count=0,
        failed_count=0,
        created_at=now + timedelta(seconds=5),
    )
    db = MagicMock()
    db.query.return_value.options.return_value.filter.return_value.order_by.return_value.limit.return_value.all.return_value = [
        waiting,
        done,
    ]
    job = ingest_job(db, profile_id, "apple_health")
    assert job is not None
    assert job.status == "running"
    assert job.discovered_count == 2
    assert job.imported_count == 1
    assert "Importing 1 of 2" in (job.message or "")
