"""persist ride heart-rate and power profiles plus source merge metadata

Revision ID: 20260923_100000
Revises: 20260922_130000
Create Date: 2026-09-23 10:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260923_100000"
down_revision: Union[str, None] = "20260922_130000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _jsonb():
    return postgresql.JSONB(astext_type=sa.Text())


def upgrade() -> None:
    op.add_column("user_activity", sa.Column("hr_profile", _jsonb(), nullable=True))
    op.add_column("user_activity", sa.Column("power_profile", _jsonb(), nullable=True))
    op.add_column("user_activity", sa.Column("source_contributions", _jsonb(), nullable=True))


def downgrade() -> None:
    op.drop_column("user_activity", "source_contributions")
    op.drop_column("user_activity", "power_profile")
    op.drop_column("user_activity", "hr_profile")
