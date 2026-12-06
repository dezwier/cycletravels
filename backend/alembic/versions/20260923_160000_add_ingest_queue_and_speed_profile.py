"""add client ingest queue and speed profile

Revision ID: 20260923_160000
Revises: 20260923_140000
Create Date: 2026-09-23 16:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260923_160000"
down_revision: Union[str, None] = "20260923_140000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _jsonb():
    return postgresql.JSONB(astext_type=sa.Text())


def upgrade() -> None:
    op.add_column("user_activity", sa.Column("speed_profile", _jsonb(), nullable=True))
    op.create_table(
        "activity_ingest_batch",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("profile_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("provider", sa.String(length=32), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False),
        sa.Column("payload", _jsonb(), nullable=True),
        sa.Column("error_message", sa.Text(), nullable=True),
        sa.Column("imported_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("duplicate_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("failed_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("started_at", sa.DateTime(), nullable=True),
        sa.Column("finished_at", sa.DateTime(), nullable=True),
        sa.ForeignKeyConstraint(["profile_id"], ["profiles.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_activity_ingest_batch_id", "activity_ingest_batch", ["id"])
    op.create_index(
        "ix_activity_ingest_batch_profile_id", "activity_ingest_batch", ["profile_id"]
    )
    op.create_index("ix_activity_ingest_batch_provider", "activity_ingest_batch", ["provider"])
    op.create_index("ix_activity_ingest_batch_status", "activity_ingest_batch", ["status"])


def downgrade() -> None:
    op.drop_index("ix_activity_ingest_batch_status", table_name="activity_ingest_batch")
    op.drop_index("ix_activity_ingest_batch_provider", table_name="activity_ingest_batch")
    op.drop_index("ix_activity_ingest_batch_profile_id", table_name="activity_ingest_batch")
    op.drop_index("ix_activity_ingest_batch_id", table_name="activity_ingest_batch")
    op.drop_table("activity_ingest_batch")
    op.drop_column("user_activity", "speed_profile")
