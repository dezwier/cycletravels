"""add gpx fields to routes

Revision ID: 20260921_170000
Revises: 20260920_120000
Create Date: 2026-09-21 17:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260921_170000"
down_revision: Union[str, None] = "20260920_120000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("routes", sa.Column("gpx_storage_key", sa.String(length=500), nullable=True))
    op.add_column(
        "routes",
        sa.Column("geometry_simplified", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
    )
    op.add_column("routes", sa.Column("distance_m", sa.Float(), nullable=True))
    op.add_column("routes", sa.Column("duration_s", sa.Integer(), nullable=True))
    op.add_column("routes", sa.Column("elevation_gain_m", sa.Float(), nullable=True))
    op.add_column("routes", sa.Column("elevation_loss_m", sa.Float(), nullable=True))
    op.add_column("routes", sa.Column("min_lat", sa.Float(), nullable=True))
    op.add_column("routes", sa.Column("max_lat", sa.Float(), nullable=True))
    op.add_column("routes", sa.Column("min_lng", sa.Float(), nullable=True))
    op.add_column("routes", sa.Column("max_lng", sa.Float(), nullable=True))
    op.create_index("ix_routes_gpx_storage_key", "routes", ["gpx_storage_key"])


def downgrade() -> None:
    op.drop_index("ix_routes_gpx_storage_key", table_name="routes")
    op.drop_column("routes", "max_lng")
    op.drop_column("routes", "min_lng")
    op.drop_column("routes", "max_lat")
    op.drop_column("routes", "min_lat")
    op.drop_column("routes", "elevation_loss_m")
    op.drop_column("routes", "elevation_gain_m")
    op.drop_column("routes", "duration_s")
    op.drop_column("routes", "distance_m")
    op.drop_column("routes", "geometry_simplified")
    op.drop_column("routes", "gpx_storage_key")
