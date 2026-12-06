"""add_activity_import_tables

Revision ID: 20260919_120000
Revises: 20251123_174541
Create Date: 2026-09-19 12:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260919_120000"
down_revision: Union[str, None] = "20251123_174541"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "connected_account",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column("profile_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("provider", sa.String(length=32), nullable=False),
        sa.Column("external_user_id", sa.String(length=128), nullable=True),
        sa.Column("display_name", sa.String(length=255), nullable=True),
        sa.Column("access_token_encrypted", sa.String(length=2048), nullable=True),
        sa.Column("refresh_token_encrypted", sa.String(length=2048), nullable=True),
        sa.Column("token_expires_at", sa.DateTime(), nullable=True),
        sa.Column("scopes", sa.String(length=255), nullable=True),
        sa.Column("cursor", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column("last_synced_at", sa.DateTime(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["profile_id"], ["profiles.id"]),
        sa.UniqueConstraint("profile_id", "provider", name="uq_connected_account_profile_provider"),
    )
    op.create_index("ix_connected_account_id", "connected_account", ["id"])
    op.create_index("ix_connected_account_profile_id", "connected_account", ["profile_id"])

    op.create_table(
        "user_activity",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column("profile_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("provider", sa.String(length=32), nullable=False),
        sa.Column("external_id", sa.String(length=128), nullable=False),
        sa.Column("name", sa.String(length=255), nullable=True),
        sa.Column("sport_type", sa.String(length=64), nullable=True),
        sa.Column("started_at", sa.DateTime(), nullable=True),
        sa.Column("duration_s", sa.Integer(), nullable=True),
        sa.Column("distance_m", sa.Float(), nullable=True),
        sa.Column("elevation_m", sa.Float(), nullable=True),
        sa.Column("start_lat", sa.Float(), nullable=True),
        sa.Column("start_lng", sa.Float(), nullable=True),
        sa.Column("min_lat", sa.Float(), nullable=True),
        sa.Column("max_lat", sa.Float(), nullable=True),
        sa.Column("min_lng", sa.Float(), nullable=True),
        sa.Column("max_lng", sa.Float(), nullable=True),
        sa.Column("geometry_simplified", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column("gpx_storage_key", sa.String(length=500), nullable=True),
        sa.Column("content_hash", sa.String(length=64), nullable=True),
        sa.Column("duplicate_of_id", postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column("visibility", sa.String(length=16), nullable=False, server_default="private"),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["profile_id"], ["profiles.id"]),
        sa.ForeignKeyConstraint(["duplicate_of_id"], ["user_activity.id"]),
        sa.UniqueConstraint(
            "profile_id", "provider", "external_id",
            name="uq_user_activity_profile_provider_external",
        ),
    )
    op.create_index("ix_user_activity_id", "user_activity", ["id"])
    op.create_index("ix_user_activity_profile_id", "user_activity", ["profile_id"])
    op.create_index("ix_user_activity_provider", "user_activity", ["provider"])
    op.create_index("ix_user_activity_started_at", "user_activity", ["started_at"])
    op.create_index("ix_user_activity_content_hash", "user_activity", ["content_hash"])
    op.create_index(
        "ix_user_activity_profile_bbox",
        "user_activity",
        ["profile_id", "min_lat", "max_lat", "min_lng", "max_lng"],
    )

    op.create_table(
        "activity_sync_job",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column("profile_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("provider", sa.String(length=32), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False, server_default="pending"),
        sa.Column("cancel_requested", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("cursor", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column("discovered_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("imported_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("skipped_duplicate_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("skipped_non_cycling_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("failed_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("rate_limited_until", sa.DateTime(), nullable=True),
        sa.Column("error_message", sa.Text(), nullable=True),
        sa.Column("worker_id", sa.String(length=64), nullable=True),
        sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.Column("started_at", sa.DateTime(), nullable=True),
        sa.Column("finished_at", sa.DateTime(), nullable=True),
        sa.ForeignKeyConstraint(["profile_id"], ["profiles.id"]),
    )
    op.create_index("ix_activity_sync_job_id", "activity_sync_job", ["id"])
    op.create_index("ix_activity_sync_job_profile_id", "activity_sync_job", ["profile_id"])
    op.create_index("ix_activity_sync_job_provider", "activity_sync_job", ["provider"])
    op.create_index("ix_activity_sync_job_status", "activity_sync_job", ["status"])
    op.create_index(
        "ix_activity_sync_job_status_created",
        "activity_sync_job",
        ["status", "created_at"],
    )


def downgrade() -> None:
    op.drop_index("ix_activity_sync_job_status_created", table_name="activity_sync_job")
    op.drop_index("ix_activity_sync_job_status", table_name="activity_sync_job")
    op.drop_index("ix_activity_sync_job_provider", table_name="activity_sync_job")
    op.drop_index("ix_activity_sync_job_profile_id", table_name="activity_sync_job")
    op.drop_index("ix_activity_sync_job_id", table_name="activity_sync_job")
    op.drop_table("activity_sync_job")

    op.drop_index("ix_user_activity_profile_bbox", table_name="user_activity")
    op.drop_index("ix_user_activity_content_hash", table_name="user_activity")
    op.drop_index("ix_user_activity_started_at", table_name="user_activity")
    op.drop_index("ix_user_activity_provider", table_name="user_activity")
    op.drop_index("ix_user_activity_profile_id", table_name="user_activity")
    op.drop_index("ix_user_activity_id", table_name="user_activity")
    op.drop_table("user_activity")

    op.drop_index("ix_connected_account_profile_id", table_name="connected_account")
    op.drop_index("ix_connected_account_id", table_name="connected_account")
    op.drop_table("connected_account")
