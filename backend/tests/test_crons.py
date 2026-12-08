"""Scheduled jobs (app/crons/crons.yaml), run by the activity-sync worker."""
import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

from datetime import datetime, timezone

from lfd_jobs import Scheduler

from app.crons import scheduler as crons
from app.workers import activity_sync_worker


def test_every_job_has_a_handler():
    assert [j.id for j in crons.yaml_jobs()] == ["analytics_prune"]
    assert all(j.id in crons.HANDLERS for j in crons.yaml_jobs())


def test_analytics_prune_keeps_400_days(monkeypatch):
    kept = []
    monkeypatch.setattr(crons.analytics, "prune", lambda keep_days: kept.append(keep_days) or 3)
    (job,) = crons.yaml_jobs()
    assert crons.HANDLERS[job.id](job.params) == 0 and kept == [400]


def test_due_on_sunday_after_0330_once():
    (job,) = crons.yaml_jobs()

    class Log:
        def __init__(self, last):
            self.last = last

        def last_started(self, _job_id):
            return self.last

    sunday = datetime(2026, 12, 13, 4, 0, tzinfo=timezone.utc)
    assert Scheduler([job], crons.HANDLERS, Log(None)).due(sunday) == [job]
    assert Scheduler([job], crons.HANDLERS, Log(sunday)).due(sunday) == []


def test_the_worker_runs_the_scheduled_jobs():
    assert activity_sync_worker.scheduled_jobs is crons.run_due
