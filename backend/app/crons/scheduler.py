"""Cycle Travels' scheduled jobs (`crons.yaml`) on the shared lfd-jobs scheduler.

Run by the Railway `cron` service every 15 minutes (`python -m app.crons.scheduler`, like the
other apps' cron services); runs are recorded in
`lfd_job_runs`, and the admin's settings for a job (Ops page) in `lfd_cron_settings`. A Postgres
advisory lock keeps two runs from overlapping. No jobs now.
"""

from __future__ import annotations

from pathlib import Path

from lfd_jobs import Scheduler, load_jobs
from lfd_jobs.cli import main
from lfd_jobs.runlog import SqlRunLog, advisory_lock, runs_table
from lfd_jobs.settings import SqlCronSettings, cron_settings_table

from app.db.session import Base, engine

CRONS_YAML = Path(__file__).with_name("crons.yaml")

# On the models' metadata too, so Alembic and tests' create_all know the tables.
runs_table(Base.metadata)
cron_settings_table(Base.metadata)

runs = SqlRunLog(engine)
cron_settings = SqlCronSettings(engine)


def yaml_jobs():
    """The jobs as crons.yaml has them (the admin's defaults)."""
    return load_jobs(CRONS_YAML)


def jobs():
    """The jobs with the admin's changes."""
    return load_jobs(CRONS_YAML, overlay=cron_settings.overlay)


HANDLERS: dict = {}

scheduler = Scheduler(jobs, HANDLERS, runs, lock=lambda: advisory_lock(engine, "cycletravels-cron"))


def run_due() -> None:
    """One scheduled pass."""
    scheduler.run_due()


if __name__ == "__main__":
    raise SystemExit(main(scheduler))
