"""lfd_config: settings edited on the shared admin's Config page (lfd-config).

Revision ID: 20261207_090000
Revises: 20261206_060000
"""

from lfd_config import config_tables
from sqlalchemy import MetaData

from alembic import op

revision = "20261207_090000"
down_revision = "20261206_060000"
branch_labels = None
depends_on = None


def upgrade() -> None:
    for table in config_tables(MetaData()):
        table.create(op.get_bind(), checkfirst=True)


def downgrade() -> None:
    for table in reversed(config_tables(MetaData())):
        table.drop(op.get_bind(), checkfirst=True)
