"""persist ride elevation profile and surface mix

Revision ID: 20260922_130000
Revises: 20260922_090000
Create Date: 2026-09-22 13:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260922_130000"
down_revision: Union[str, None] = "20260922_090000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _jsonb():
    return postgresql.JSONB(astext_type=sa.Text())


def upgrade() -> None:
    op.add_column("user_activity", sa.Column("elevation_profile", _jsonb(), nullable=True))
    op.add_column("user_activity", sa.Column("elevation_loss_m", sa.Float(), nullable=True))
    op.add_column("user_activity", sa.Column("surface_mix", _jsonb(), nullable=True))


def downgrade() -> None:
    op.drop_column("user_activity", "surface_mix")
    op.drop_column("user_activity", "elevation_loss_m")
    op.drop_column("user_activity", "elevation_profile")
