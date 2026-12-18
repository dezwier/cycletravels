"""Scheduled jobs (app/crons/crons.yaml), run by the cron service."""
import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

from app.crons import scheduler as crons


def test_every_job_has_a_handler():
    assert [j.id for j in crons.yaml_jobs()] == []
    assert all(j.id in crons.HANDLERS for j in crons.yaml_jobs())
