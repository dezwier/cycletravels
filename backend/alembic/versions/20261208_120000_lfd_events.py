"""lfd_events: usage events for the shared admin's Analytics page (lfd-analytics).

Revision ID: 20261208_120000
Revises: 20261207_090000
"""

import sqlalchemy as sa
from lfd_analytics import analytics_tables

from alembic import op

revision = "20261208_120000"
down_revision = "20261207_090000"
branch_labels = None
depends_on = None


def upgrade() -> None:
    analytics_tables(sa.MetaData()).create(op.get_bind(), checkfirst=True)


def downgrade() -> None:
    op.drop_table("lfd_events")
