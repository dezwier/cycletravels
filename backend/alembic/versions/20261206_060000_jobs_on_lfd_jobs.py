"""Background jobs move to the shared lfd_jobs queue

activity_sync_job, activity_ingest_batch and provider_event held execution state (status,
progress, cursor, errors, rate-limit waits). That now lives only on lfd_jobs rows, kinds
sync, ingest and webhook (learnfromdata shared/jobs/SPEC.md).

Copied over: every open job, the newest finished sync per account (its status card, and the
cursor a paused sync resumes from), and uploads finished in the last day (the upload card).
Running jobs go back to pending; the new worker picks them up. The three tables are dropped.

Revision ID: 20261206_060000
Revises: 20261204_170000
Create Date: 2026-12-06 06:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from lfd_jobs.queue import jobs_table
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20261206_060000"
down_revision: Union[str, None] = "20261204_170000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _utc(column: str) -> str:
    return f"({column} AT TIME ZONE 'UTC')"


def upgrade() -> None:
    jobs_table(sa.MetaData()).create(op.get_bind(), checkfirst=True)

    op.execute(
        f"""
        INSERT INTO lfd_jobs (
            id, queue, kind, subject, owner, payload, progress, status, error, priority, dedupe_key,
            attempts, max_attempts, cancel_requested, run_after, created_at, updated_at, started_at,
            finished_at
        )
        SELECT
            j.id::text, 'default', 'sync',
            'profile:' || j.profile_id::text || ':' || j.provider,
            j.profile_id::text,
            json_build_object('profile_id', j.profile_id::text, 'provider', j.provider, 'mode', j.mode,
                              'cursor', COALESCE(j.cursor, '{{}}'::jsonb)),
            json_strip_nulls(json_build_object(
                'message', j.message,
                'discovered_count', j.discovered_count, 'imported_count', j.imported_count,
                'skipped_duplicate_count', j.skipped_duplicate_count,
                'skipped_non_cycling_count', j.skipped_non_cycling_count, 'failed_count', j.failed_count,
                'rate_limited_until', CASE WHEN j.status IN ('pending', 'running') THEN j.rate_limited_until END
            )),
            CASE j.status WHEN 'running' THEN 'pending' WHEN 'cancelling' THEN 'cancelled' ELSE j.status END,
            j.error_message, j.priority, NULL, 0, 5, false,
            GREATEST(now(), COALESCE({_utc('j.rate_limited_until')}, now())),
            {_utc('j.created_at')}, now(), {_utc('j.started_at')},
            CASE WHEN j.status IN ('completed', 'failed', 'cancelled', 'cancelling')
                 THEN COALESCE({_utc('j.finished_at')}, now()) END
        FROM activity_sync_job j
        WHERE j.status IN ('pending', 'running', 'cancelling')
           OR j.id IN (
                SELECT DISTINCT ON (profile_id, provider) id
                FROM activity_sync_job
                WHERE status NOT IN ('pending', 'running', 'cancelling')
                  AND NOT EXISTS (
                      SELECT 1 FROM activity_sync_job a
                      WHERE a.profile_id = activity_sync_job.profile_id
                        AND a.provider = activity_sync_job.provider
                        AND a.status IN ('pending', 'running', 'cancelling'))
                ORDER BY profile_id, provider, created_at DESC
           )
        """
    )

    # One active sync per account joins new requests (the newest, should there be two).
    op.execute(
        """
        UPDATE lfd_jobs SET dedupe_key = subject
        WHERE id IN (
            SELECT DISTINCT ON (subject) id FROM lfd_jobs
            WHERE kind = 'sync' AND status = 'pending'
            ORDER BY subject, created_at DESC
        )
        """
    )

    op.execute(
        f"""
        INSERT INTO lfd_jobs (
            id, queue, kind, subject, owner, payload, result, status, error, priority, attempts,
            max_attempts, cancel_requested, run_after, created_at, updated_at, started_at, finished_at
        )
        SELECT
            b.id::text, 'default', 'ingest',
            'profile:' || b.profile_id::text || ':' || b.provider,
            b.profile_id::text,
            CASE WHEN b.payload IS NOT NULL AND b.status IN ('pending', 'running')
                 THEN json_build_object('profile_id', b.profile_id::text, 'provider', b.provider,
                                        'activity', b.payload)
                 ELSE json_build_object('profile_id', b.profile_id::text, 'provider', b.provider) END,
            CASE WHEN b.status IN ('completed', 'failed')
                 THEN json_build_object('imported', b.imported_count, 'duplicate', b.duplicate_count,
                                        'failed', b.failed_count) END,
            CASE b.status WHEN 'running' THEN 'pending' ELSE b.status END,
            b.error_message, 0, 0, 1, false, now(),
            {_utc('b.created_at')}, now(), {_utc('b.started_at')}, {_utc('b.finished_at')}
        FROM activity_ingest_batch b
        WHERE b.status IN ('pending', 'running')
           OR b.created_at > (now() AT TIME ZONE 'UTC') - interval '1 day'
        """
    )

    op.execute(
        f"""
        INSERT INTO lfd_jobs (
            id, queue, kind, subject, payload, status, priority, attempts, max_attempts,
            cancel_requested, run_after, created_at, updated_at
        )
        SELECT
            e.id::text, 'default', 'webhook', 'strava:' || COALESCE(e.external_user_id, ''),
            json_build_object('provider', e.provider, 'external_user_id', e.external_user_id,
                              'object_type', e.object_type, 'object_id', e.object_id,
                              'aspect_type', e.aspect_type, 'payload', COALESCE(e.payload, '{{}}'::jsonb)),
            'pending', 0, 0, 1, false, now(), {_utc('e.created_at')}, now()
        FROM provider_event e
        WHERE e.status = 'pending'
        """
    )

    op.drop_table("activity_sync_job")
    op.drop_table("activity_ingest_batch")
    op.drop_table("provider_event")


def downgrade() -> None:
    """Recreates the three tables with the open jobs and each account's newest sync."""
    uuid = postgresql.UUID(as_uuid=True)
    jsonb = postgresql.JSONB()
    op.create_table(
        "activity_sync_job",
        sa.Column("id", uuid, primary_key=True, index=True),
        sa.Column("profile_id", uuid, sa.ForeignKey("profiles.id"), nullable=False, index=True),
        sa.Column("provider", sa.String(32), nullable=False, index=True),
        sa.Column("status", sa.String(16), nullable=False, index=True),
        sa.Column("mode", sa.String(16), nullable=False, server_default="delta"),
        sa.Column("priority", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("message", sa.Text()),
        sa.Column("cancel_requested", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("cursor", jsonb),
        sa.Column("discovered_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("imported_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("skipped_duplicate_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("skipped_non_cycling_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("failed_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("rate_limited_until", sa.DateTime()),
        sa.Column("error_message", sa.Text()),
        sa.Column("worker_id", sa.String(64)),
        sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.Column("started_at", sa.DateTime()),
        sa.Column("finished_at", sa.DateTime()),
    )
    op.create_table(
        "activity_ingest_batch",
        sa.Column("id", uuid, primary_key=True, index=True),
        sa.Column("profile_id", uuid, sa.ForeignKey("profiles.id"), nullable=False, index=True),
        sa.Column("provider", sa.String(32), nullable=False, index=True),
        sa.Column("status", sa.String(16), nullable=False, index=True),
        sa.Column("payload", jsonb),
        sa.Column("error_message", sa.Text()),
        sa.Column("imported_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("duplicate_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("failed_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("started_at", sa.DateTime()),
        sa.Column("finished_at", sa.DateTime()),
    )
    op.create_table(
        "provider_event",
        sa.Column("id", uuid, primary_key=True, index=True),
        sa.Column("provider", sa.String(32), nullable=False, index=True),
        sa.Column("external_user_id", sa.String(128), index=True),
        sa.Column("object_type", sa.String(32), nullable=False),
        sa.Column("object_id", sa.String(128), nullable=False),
        sa.Column("aspect_type", sa.String(32), nullable=False),
        sa.Column("status", sa.String(16), nullable=False, index=True),
        sa.Column("payload", jsonb),
        sa.Column("error_message", sa.Text()),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("processed_at", sa.DateTime()),
    )
    naive = "AT TIME ZONE 'UTC'"
    op.execute(
        f"""
        INSERT INTO activity_sync_job (
            id, profile_id, provider, status, mode, priority, message, cancel_requested, cursor,
            discovered_count, imported_count, skipped_duplicate_count, skipped_non_cycling_count,
            failed_count, rate_limited_until, error_message, attempts, created_at, updated_at,
            started_at, finished_at
        )
        SELECT
            id::uuid, (payload->>'profile_id')::uuid, payload->>'provider',
            CASE WHEN status = 'running' THEN 'pending' ELSE status END,
            COALESCE(payload->>'mode', 'delta'), priority, progress->>'message', cancel_requested,
            (payload->'cursor')::jsonb,
            COALESCE((progress->>'discovered_count')::int, 0), COALESCE((progress->>'imported_count')::int, 0),
            COALESCE((progress->>'skipped_duplicate_count')::int, 0),
            COALESCE((progress->>'skipped_non_cycling_count')::int, 0),
            COALESCE((progress->>'failed_count')::int, 0),
            (progress->>'rate_limited_until')::timestamp, error, 0,
            created_at {naive}, updated_at {naive}, started_at {naive}, finished_at {naive}
        FROM lfd_jobs WHERE kind = 'sync'
        """
    )
    op.execute(
        f"""
        INSERT INTO activity_ingest_batch (id, profile_id, provider, status, payload, error_message,
            imported_count, duplicate_count, failed_count, created_at, started_at, finished_at)
        SELECT id::uuid, (payload->>'profile_id')::uuid, payload->>'provider',
            CASE WHEN status = 'running' THEN 'pending' WHEN status = 'cancelled' THEN 'failed' ELSE status END,
            (payload->'activity')::jsonb, error,
            COALESCE((result->>'imported')::int, 0), COALESCE((result->>'duplicate')::int, 0),
            COALESCE((result->>'failed')::int, 0),
            created_at {naive}, started_at {naive}, finished_at {naive}
        FROM lfd_jobs WHERE kind = 'ingest'
        """
    )
    op.execute(
        f"""
        INSERT INTO provider_event (id, provider, external_user_id, object_type, object_id, aspect_type,
            status, payload, error_message, created_at)
        SELECT id::uuid, payload->>'provider', payload->>'external_user_id', payload->>'object_type',
            payload->>'object_id', payload->>'aspect_type',
            CASE WHEN status IN ('pending', 'running') THEN 'pending' WHEN status = 'completed' THEN 'processed'
                 ELSE 'failed' END,
            (payload->'payload')::jsonb, error, created_at {naive}
        FROM lfd_jobs WHERE kind = 'webhook'
        """
    )
    jobs_table(sa.MetaData()).drop(op.get_bind(), checkfirst=True)
