"""Scheduled jobs: lfd_job_runs (their history) and lfd_cron_settings (the admin's changes).

Revision ID: 20261208_150000
Revises: 20261208_120000
"""

import sqlalchemy as sa
from lfd_jobs.runlog import runs_table
from lfd_jobs.settings import cron_settings_table

from alembic import op

revision = "20261208_150000"
down_revision = "20261208_120000"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    runs_table(sa.MetaData()).create(bind, checkfirst=True)
    cron_settings_table(sa.MetaData()).create(bind, checkfirst=True)


def downgrade() -> None:
    op.drop_table("lfd_cron_settings")
    op.drop_table("lfd_job_runs")
