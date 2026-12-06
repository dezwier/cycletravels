"""add surface profile, waypoints, and elevation profile

Revision ID: 20260922_090000
Revises: 20260921_170000
Create Date: 2026-09-22 09:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260922_090000"
down_revision: Union[str, None] = "20260921_170000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _jsonb():
    return postgresql.JSONB(astext_type=sa.Text())


def upgrade() -> None:
    op.add_column("routes", sa.Column("waypoints", _jsonb(), nullable=True))
    op.add_column("routes", sa.Column("builder_prefs", _jsonb(), nullable=True))
    op.add_column("routes", sa.Column("elevation_profile", _jsonb(), nullable=True))
    op.add_column("routes", sa.Column("surface_mix", _jsonb(), nullable=True))
    op.add_column("routes", sa.Column("surface_profile", _jsonb(), nullable=True))
    op.add_column("user_activity", sa.Column("surface_profile", _jsonb(), nullable=True))


def downgrade() -> None:
    op.drop_column("user_activity", "surface_profile")
    op.drop_column("routes", "surface_profile")
    op.drop_column("routes", "surface_mix")
    op.drop_column("routes", "elevation_profile")
    op.drop_column("routes", "builder_prefs")
    op.drop_column("routes", "waypoints")
