"""No scheduled jobs and no cron service: lfd_job_runs and lfd_cron_settings go.

Revision ID: 20261218_120000
Revises: 20261209_120000
"""

import sqlalchemy as sa
from lfd_jobs.runlog import runs_table
from lfd_jobs.settings import cron_settings_table

from alembic import op

revision = "20261218_120000"
down_revision = "20261209_120000"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("DROP TABLE IF EXISTS lfd_cron_settings")
    op.execute("DROP TABLE IF EXISTS lfd_job_runs")


def downgrade() -> None:
    bind = op.get_bind()
    runs_table(sa.MetaData()).create(bind, checkfirst=True)
    cron_settings_table(sa.MetaData()).create(bind, checkfirst=True)
