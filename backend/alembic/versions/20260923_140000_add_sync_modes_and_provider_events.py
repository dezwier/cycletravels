"""add sync job modes and provider event inbox

Revision ID: 20260923_140000
Revises: 20260923_100000
Create Date: 2026-09-23 14:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260923_140000"
down_revision: Union[str, None] = "20260923_100000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _jsonb():
    return postgresql.JSONB(astext_type=sa.Text())


def upgrade() -> None:
    op.add_column(
        "activity_sync_job",
        sa.Column("mode", sa.String(length=16), nullable=False, server_default="delta"),
    )
    op.add_column(
        "activity_sync_job",
        sa.Column("priority", sa.Integer(), nullable=False, server_default="0"),
    )
    op.add_column("activity_sync_job", sa.Column("message", sa.Text(), nullable=True))
    op.create_table(
        "provider_event",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("provider", sa.String(length=32), nullable=False),
        sa.Column("external_user_id", sa.String(length=128), nullable=True),
        sa.Column("object_type", sa.String(length=32), nullable=False),
        sa.Column("object_id", sa.String(length=128), nullable=False),
        sa.Column("aspect_type", sa.String(length=32), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False),
        sa.Column("payload", _jsonb(), nullable=True),
        sa.Column("error_message", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("processed_at", sa.DateTime(), nullable=True),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_provider_event_id", "provider_event", ["id"])
    op.create_index("ix_provider_event_provider", "provider_event", ["provider"])
    op.create_index(
        "ix_provider_event_external_user_id", "provider_event", ["external_user_id"]
    )
    op.create_index("ix_provider_event_status", "provider_event", ["status"])


def downgrade() -> None:
    op.drop_index("ix_provider_event_status", table_name="provider_event")
    op.drop_index("ix_provider_event_external_user_id", table_name="provider_event")
    op.drop_index("ix_provider_event_provider", table_name="provider_event")
    op.drop_index("ix_provider_event_id", table_name="provider_event")
    op.drop_table("provider_event")
    op.drop_column("activity_sync_job", "message")
    op.drop_column("activity_sync_job", "priority")
    op.drop_column("activity_sync_job", "mode")
