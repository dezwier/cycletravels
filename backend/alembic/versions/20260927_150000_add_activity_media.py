"""ride photos and videos

Revision ID: 20260927_150000
Revises: 20260923_180000
Create Date: 2026-09-27 15:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260927_150000"
down_revision: Union[str, None] = "20260923_180000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "activity_media",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("activity_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("profile_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("kind", sa.String(length=16), nullable=False),
        sa.Column("filename", sa.String(length=255), nullable=False),
        sa.Column("captured_at", sa.DateTime(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(
            ["activity_id"],
            ["user_activity.id"],
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(["profile_id"], ["profiles.id"]),
        sa.UniqueConstraint("filename", name="uq_activity_media_filename"),
    )
    op.create_index("ix_activity_media_activity_id", "activity_media", ["activity_id"])
    op.create_index("ix_activity_media_profile_id", "activity_media", ["profile_id"])
    op.create_index("ix_activity_media_captured_at", "activity_media", ["captured_at"])


def downgrade() -> None:
    op.drop_index("ix_activity_media_captured_at", table_name="activity_media")
    op.drop_index("ix_activity_media_profile_id", table_name="activity_media")
    op.drop_index("ix_activity_media_activity_id", table_name="activity_media")
    op.drop_table("activity_media")
