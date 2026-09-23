from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from typing import Optional
from uuid import UUID

from sqlalchemy.orm import Session

from app.core.crypto import decrypt_secret, encrypt_secret
from app.models.activity_sync_job import (
    STATUS_CANCELLED,
    STATUS_CANCELLING,
    STATUS_COMPLETED,
    STATUS_FAILED,
    STATUS_PENDING,
    ActivitySyncJob,
)
from app.models.connected_account import ConnectedAccount
from app.models.user_activity import UserActivity
from app.services.activity_import import import_gpx
from app.services.providers import get_provider
from app.services.sensor_profile import sensors_fetched
from app.services.providers.base import (
    ListedActivity,
    ProviderAuthError,
    ProviderNotConfigured,
    RateLimitError,
)
from app.services.sync_queue import touch_job

logger = logging.getLogger(__name__)


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def process_job(db: Session, job: ActivitySyncJob) -> None:
    try:
        _process_job_inner(db, job)
    except RateLimitError as exc:
        _pause_for_rate_limit(db, job, exc)
    except ProviderAuthError as exc:
        _fail(db, job, str(exc))
    except ProviderNotConfigured as exc:
        _fail(db, job, str(exc))
    except Exception as exc:
        if _looks_like_rate_limit(exc):
            from app.services.providers.strava_rate_limit import next_short_reset, naive_utc

            _pause_for_rate_limit(
                db,
                job,
                RateLimitError(
                    naive_utc(next_short_reset()),
                    message="Strava 429 Too Many Requests. Waiting for the next 15-minute window.",
                    kind="short",
                ),
            )
            return
        logger.exception("Job %s failed", job.id)
        _fail(db, job, "Sync failed unexpectedly")


def _looks_like_rate_limit(exc: BaseException) -> bool:
    text = str(exc).lower()
    return "429" in text or "rate limit" in text or "too many requests" in text


def _pause_for_rate_limit(db: Session, job: ActivitySyncJob, exc: RateLimitError) -> None:
    cursor = dict(job.cursor or {})
    cursor["rate_limit"] = {"kind": exc.kind, "message": str(exc)}
    job.cursor = cursor
    job.rate_limited_until = exc.retry_at
    job.error_message = str(exc)
    job.status = STATUS_PENDING
    job.worker_id = None
    job.updated_at = _utcnow()
    db.add(job)
    db.commit()
    logger.info("Job %s rate-limited (%s) until %s", job.id, exc.kind, exc.retry_at)


def _process_job_inner(db: Session, job: ActivitySyncJob) -> None:
    account = (
        db.query(ConnectedAccount)
        .filter(
            ConnectedAccount.profile_id == job.profile_id,
            ConnectedAccount.provider == job.provider,
        )
        .first()
    )
    if account is None:
        _fail(db, job, f"No {job.provider} account connected")
        return

    provider = get_provider(job.provider)
    access_token = _fresh_access_token(db, account, provider)
    # New jobs must rediscover. Reusing a completed import cursor skipped the rest
    # of Strava history after the first batch of already-imported rides.
    cursor = dict(job.cursor or {})
    known_ids = _skip_external_ids(db, job.profile_id, job.provider)

    if cursor.get("phase") != "import":
        _discover(db, job, account, provider, cursor, known_ids)
        cursor = dict(job.cursor or {})
        if _should_stop(db, job):
            return

    ids: list[dict] = list((job.cursor or {}).get("ids") or [])
    index = int((job.cursor or {}).get("index") or 0)
    job.discovered_count = max(job.discovered_count, len(ids) + job.skipped_duplicate_count)
    touch_job(db, job)

    while index < len(ids):
        if _should_stop(db, job):
            return
        item = ids[index]
        listed = ListedActivity(
            external_id=str(item["external_id"]),
            name=item.get("name") or "Ride",
            sport_type=item.get("sport_type") or "",
            started_at=_parse_dt(item.get("started_at")),
            duration_s=item.get("duration_s"),
            distance_m=item.get("distance_m"),
            elevation_m=item.get("elevation_m"),
            is_cycling=True,
        )
        if listed.external_id in known_ids:
            job.skipped_duplicate_count += 1
        else:
            try:
                access_token = _fresh_access_token(db, account, provider)
                track = provider.fetch_track(access_token, listed)
                result = import_gpx(
                    db,
                    profile_id=job.profile_id,
                    provider=job.provider,
                    external_id=listed.external_id,
                    gpx_bytes=track.gpx_bytes,
                    name=track.name or listed.name,
                    sport_type=track.sport_type or listed.sport_type,
                    started_at=track.started_at or listed.started_at,
                    duration_s=track.duration_s if track.duration_s is not None else listed.duration_s,
                    distance_m=track.distance_m if track.distance_m is not None else listed.distance_m,
                    elevation_m=track.elevation_m if track.elevation_m is not None else listed.elevation_m,
                )
                if result.status == "imported":
                    job.imported_count += 1
                    known_ids.add(listed.external_id)
                elif result.status == "enriched":
                    job.imported_count += 1
                    known_ids.add(listed.external_id)
                else:
                    job.skipped_duplicate_count += 1
                    known_ids.add(listed.external_id)
            except RateLimitError:
                job.cursor = {"phase": "import", "ids": ids, "index": index}
                db.add(job)
                db.commit()
                raise
            except Exception:
                logger.exception("Failed importing %s activity %s", job.provider, listed.external_id)
                job.failed_count += 1

        index += 1
        job.cursor = {"phase": "import", "ids": ids, "index": index}
        job.updated_at = _utcnow()
        db.add(job)
        db.commit()
        db.refresh(job)

    account.cursor = None
    account.last_synced_at = _utcnow()
    db.add(account)
    job.status = STATUS_COMPLETED
    job.finished_at = _utcnow()
    job.updated_at = _utcnow()
    db.add(job)
    db.commit()


def _discover(
    db: Session,
    job: ActivitySyncJob,
    account: ConnectedAccount,
    provider,
    cursor: dict,
    known_ids: set[str],
) -> None:
    ids: list[dict] = list(cursor.get("ids") or [])
    list_cursor = cursor.get("list_cursor")
    cycling_seen = int(cursor.get("cycling_seen") or 0)
    while True:
        if _should_stop(db, job):
            return
        access_token = _fresh_access_token(db, account, provider)
        page = provider.list_activities(access_token, list_cursor)
        for listed in page.activities:
            if not listed.is_cycling:
                job.skipped_non_cycling_count += 1
                continue
            cycling_seen += 1
            payload = {
                "external_id": listed.external_id,
                "name": listed.name,
                "sport_type": listed.sport_type,
                "started_at": listed.started_at.isoformat() if listed.started_at else None,
                "duration_s": listed.duration_s,
                "distance_m": listed.distance_m,
                "elevation_m": listed.elevation_m,
            }
            if listed.external_id in known_ids or any(
                item["external_id"] == listed.external_id for item in ids
            ):
                job.skipped_duplicate_count += 1
                continue
            ids.append(payload)
        list_cursor = page.next_cursor
        job.cursor = {
            "phase": "discover",
            "ids": ids,
            "list_cursor": list_cursor,
            "cycling_seen": cycling_seen,
        }
        job.discovered_count = cycling_seen
        job.updated_at = _utcnow()
        db.add(job)
        db.commit()
        db.refresh(job)
        if page.done:
            break
        if not page.activities:
            break
    job.cursor = {"phase": "import", "ids": ids, "index": 0}
    job.discovered_count = cycling_seen
    job.updated_at = _utcnow()
    db.add(job)
    db.commit()
    db.refresh(job)


def _skip_external_ids(db: Session, profile_id: UUID, provider: str) -> set[str]:
    rows = (
        db.query(UserActivity)
        .filter(UserActivity.profile_id == profile_id, UserActivity.provider == provider)
        .all()
    )
    skip = set()
    for row in rows:
        if sensors_fetched(row, provider):
            skip.add(row.external_id)
    return skip


def _known_external_ids(db: Session, profile_id: UUID, provider: str) -> set[str]:
    return _skip_external_ids(db, profile_id, provider)


def _fresh_access_token(db: Session, account: ConnectedAccount, provider) -> str:
    if not account.access_token_encrypted:
        raise ProviderAuthError("Missing access token")
    access = decrypt_secret(account.access_token_encrypted)
    expires = account.token_expires_at
    needs_refresh = False
    if expires is not None:
        needs_refresh = expires <= _utcnow() + timedelta(minutes=2)
    if not needs_refresh:
        return access
    if not account.refresh_token_encrypted:
        raise ProviderAuthError("Access token expired")
    tokens = provider.refresh(decrypt_secret(account.refresh_token_encrypted))
    account.access_token_encrypted = encrypt_secret(tokens.access_token)
    if tokens.refresh_token:
        account.refresh_token_encrypted = encrypt_secret(tokens.refresh_token)
    account.token_expires_at = tokens.expires_at
    account.updated_at = _utcnow()
    db.add(account)
    db.commit()
    db.refresh(account)
    return tokens.access_token


def _should_stop(db: Session, job: ActivitySyncJob) -> bool:
    db.refresh(job)
    if job.cancel_requested or job.status == STATUS_CANCELLING:
        job.status = STATUS_CANCELLED
        job.finished_at = _utcnow()
        job.updated_at = _utcnow()
        db.add(job)
        db.commit()
        return True
    return False


def _fail(db: Session, job: ActivitySyncJob, message: str) -> None:
    job.status = STATUS_FAILED
    job.error_message = message[:2000]
    job.finished_at = _utcnow()
    job.updated_at = _utcnow()
    db.add(job)
    db.commit()


def _parse_dt(value: Optional[str]):
    if not value:
        return None
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00")).replace(tzinfo=None)
    except ValueError:
        return None
