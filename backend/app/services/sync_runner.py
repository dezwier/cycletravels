from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from typing import Optional
from uuid import UUID

from sqlalchemy.orm import Session

from app.core.crypto import decrypt_secret, encrypt_secret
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
from app.services.sync_modes import (
    MODE_BACKFILL,
    MODE_CHECK,
    MODE_DELTA,
    MODE_EVENT,
    provider_label,
)
from app.services.job_queue import SyncJob, queue
from app.services.sync_queue import progress_message
from app.services.sync_watermark import (
    after_epoch,
    in_check_cooldown,
    parse_dt,
    touch_check,
    update_watermark,
    watermark,
)

logger = logging.getLogger(__name__)


STATUS_CANCELLED = "cancelled"
STATUS_CANCELLING = "cancelling"
STATUS_COMPLETED = "completed"
STATUS_FAILED = "failed"
STATUS_PENDING = "pending"


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _save(db: Session, job: SyncJob) -> None:
    """Commit the app's rows, then record the job's cursor, counts and message on its row
    (renewing the lease). Raises LeaseLost when another worker took the job."""
    db.commit()
    job.updated_at = _utcnow()
    held = getattr(job, "job", None)
    if held is not None and held.lease_token:
        queue.progress(held, job.progress(), payload=job.payload())


def process_job(db: Session, job: SyncJob) -> None:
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


def _pause_for_rate_limit(db: Session, job: SyncJob, exc: RateLimitError) -> None:
    cursor = dict(job.cursor or {})
    cursor["rate_limit"] = {"kind": exc.kind, "message": str(exc)}
    job.cursor = cursor
    job.rate_limited_until = exc.retry_at
    job.error_message = str(exc)
    job.status = STATUS_PENDING
    job.outcome = "rate_limited"
    job.message = progress_message(job)
    db.commit()
    logger.info("Job %s rate-limited (%s) until %s", job.id, exc.kind, exc.retry_at)


def _process_job_inner(db: Session, job: SyncJob) -> None:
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
    cursor = dict(job.cursor or {})
    mode = job.mode or cursor.get("mode") or MODE_DELTA
    force = bool(cursor.get("force"))
    job.mode = mode
    _set_message(db, job, progress_message(job))

    if mode == MODE_CHECK and cursor.get("phase") != "import":
        if _run_check(db, job, account, provider, force=force):
            return
        mode = job.mode
        cursor = dict(job.cursor or {})

    if mode == MODE_EVENT and cursor.get("phase") != "discover":
        if not (cursor.get("ids") or []):
            _complete(db, job, account, imported=False)
            return

    known_ids = _skip_external_ids(db, job.profile_id, job.provider)

    if cursor.get("phase") != "import":
        _discover(db, job, account, provider, cursor, known_ids, mode=mode)
        cursor = dict(job.cursor or {})
        if _should_stop(db, job):
            return

    _import_queued(db, job, account, provider, known_ids)
    if _should_stop(db, job):
        return
    if job.status in (STATUS_CANCELLED, STATUS_FAILED, STATUS_PENDING):
        return

    newest = _newest_from_job(job, account)
    update_watermark(
        account,
        newest_external_id=newest[0],
        newest_started_at=newest[1],
        backfill_complete=True if mode == MODE_BACKFILL else watermark(account).get("backfill_complete"),
    )
    db.add(account)
    _complete(db, job, account, imported=job.imported_count > 0)


def _run_check(db: Session, job: SyncJob, account: ConnectedAccount, provider, *, force: bool) -> bool:
    cursor = dict(job.cursor or {})
    cursor["phase"] = "check"
    cursor["mode"] = MODE_CHECK
    job.cursor = cursor
    _set_message(db, job, f"Checking {provider_label(job.provider)} for new rides")
    if in_check_cooldown(account, force=force):
        touch_check(account)
        db.add(account)
        _complete(db, job, account, imported=False, noop=True)
        return True
    access_token = _fresh_access_token(db, account, provider)
    probe = provider.probe_changes(access_token, watermark(account))
    touch_check(account)
    db.add(account)
    db.commit()
    if not probe.needs_sync:
        _complete(db, job, account, imported=False, noop=True)
        return True
    job.mode = MODE_DELTA
    cursor = dict(job.cursor or {})
    cursor["mode"] = MODE_DELTA
    cursor["phase"] = "discover"
    cursor["force"] = True
    job.cursor = cursor
    _set_message(db, job, f"{len(probe.sample_ids) or 'New'} new rides to import")
    return False


def _discover(
    db: Session,
    job: SyncJob,
    account: ConnectedAccount,
    provider,
    cursor: dict,
    known_ids: set[str],
    *,
    mode: str,
) -> None:
    ids: list[dict] = list(cursor.get("ids") or [])
    list_cursor = cursor.get("list_cursor")
    if list_cursor is None and mode == MODE_DELTA:
        epoch = after_epoch(account)
        if epoch is not None:
            list_cursor = {"after": epoch}
    cycling_seen = int(cursor.get("cycling_seen") or 0)
    mark = watermark(account)
    stop_started = parse_dt(mark.get("newest_started_at")) if mode == MODE_DELTA else None
    consecutive_known_pages = 0
    while True:
        if _should_stop(db, job):
            return
        access_token = _fresh_access_token(db, account, provider)
        page = provider.list_activities(access_token, list_cursor)
        page_known = 0
        page_cycling = 0
        older_than_mark = 0
        for listed in page.activities:
            if not listed.is_cycling:
                job.skipped_non_cycling_count += 1
                continue
            page_cycling += 1
            cycling_seen += 1
            if stop_started and listed.started_at and listed.started_at < stop_started - timedelta(minutes=5):
                older_than_mark += 1
            payload = _listed_payload(listed)
            if listed.external_id in known_ids or any(
                item["external_id"] == listed.external_id for item in ids
            ):
                job.skipped_duplicate_count += 1
                page_known += 1
                continue
            ids.append(payload)
        list_cursor = page.next_cursor
        job.cursor = {
            "mode": mode,
            "phase": "discover",
            "ids": ids,
            "list_cursor": list_cursor,
            "cycling_seen": cycling_seen,
        }
        job.discovered_count = cycling_seen
        job.message = progress_message(job)
        _save(db, job)
        if page.done:
            break
        if not page.activities:
            break
        if mode == MODE_DELTA and page_cycling and page_known == page_cycling:
            consecutive_known_pages += 1
            if consecutive_known_pages >= 1:
                break
        else:
            consecutive_known_pages = 0
        if mode == MODE_DELTA and page_cycling and older_than_mark == page_cycling:
            break
        if mode == MODE_EVENT:
            break
    job.cursor = {"mode": mode, "phase": "import", "ids": ids, "index": 0}
    job.discovered_count = cycling_seen
    job.message = progress_message(job)
    _save(db, job)


def _import_queued(db: Session, job: SyncJob, account: ConnectedAccount, provider, known_ids: set[str]) -> None:
    ids: list[dict] = list((job.cursor or {}).get("ids") or [])
    index = int((job.cursor or {}).get("index") or 0)
    mode = job.mode or (job.cursor or {}).get("mode") or MODE_DELTA
    job.discovered_count = max(job.discovered_count, len(ids) + job.skipped_duplicate_count)
    job.message = progress_message(job)
    _save(db, job)

    while index < len(ids):
        if _should_stop(db, job):
            return
        item = ids[index]
        listed = _hydrate_listed(db, job, account, provider, item)
        if listed is None:
            job.failed_count += 1
            item["synced"] = False
            index += 1
            _save_import_cursor(db, job, ids, index, mode)
            continue
        if not listed.is_cycling:
            job.skipped_non_cycling_count += 1
            index += 1
            _save_import_cursor(db, job, ids, index, mode)
            continue
        if listed.external_id in known_ids and mode != MODE_EVENT:
            job.skipped_duplicate_count += 1
            item["synced"] = True
        else:
            try:
                access_token = _fresh_access_token(db, account, provider)
                track = provider.fetch_track(access_token, listed)
                cursor = dict(job.cursor or {})
                cursor["phase"] = "enrich"
                job.cursor = cursor
                job.message = "Matching with rides you already have"
                _save(db, job)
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
                    elapsed_s=track.elapsed_s if track.elapsed_s is not None else listed.elapsed_s,
                    distance_m=track.distance_m if track.distance_m is not None else listed.distance_m,
                    elevation_m=track.elevation_m if track.elevation_m is not None else listed.elevation_m,
                )
                if result.status in ("imported", "enriched"):
                    job.imported_count += 1
                    known_ids.add(listed.external_id)
                    item["synced"] = True
                else:
                    job.skipped_duplicate_count += 1
                    known_ids.add(listed.external_id)
                    item["synced"] = True
            except RateLimitError:
                job.cursor = {"mode": mode, "phase": "import", "ids": ids, "index": index}
                _save(db, job)
                raise
            except Exception:
                logger.exception("Failed importing %s activity %s", job.provider, listed.external_id)
                job.failed_count += 1
                item["synced"] = False

        index += 1
        _save_import_cursor(db, job, ids, index, mode)


def _hydrate_listed(db, job, account, provider, item: dict) -> Optional[ListedActivity]:
    if item.get("name") or item.get("sport_type") or item.get("started_at"):
        return ListedActivity(
            external_id=str(item["external_id"]),
            name=item.get("name") or "Ride",
            sport_type=item.get("sport_type") or "",
            started_at=parse_dt(item.get("started_at")),
            duration_s=item.get("duration_s"),
            elapsed_s=item.get("elapsed_s"),
            distance_m=item.get("distance_m"),
            elevation_m=item.get("elevation_m"),
            is_cycling=True,
        )
    try:
        access_token = _fresh_access_token(db, account, provider)
        return provider.get_activity(access_token, str(item["external_id"]))
    except Exception:
        logger.exception("Failed loading %s activity %s", job.provider, item.get("external_id"))
        return None


def _listed_payload(listed: ListedActivity) -> dict:
    return {
        "external_id": listed.external_id,
        "name": listed.name,
        "sport_type": listed.sport_type,
        "started_at": listed.started_at.isoformat() if listed.started_at else None,
        "duration_s": listed.duration_s,
        "elapsed_s": listed.elapsed_s,
        "distance_m": listed.distance_m,
        "elevation_m": listed.elevation_m,
    }


def _save_import_cursor(db: Session, job: SyncJob, ids: list[dict], index: int, mode: str) -> None:
    job.cursor = {"mode": mode, "phase": "import", "ids": ids, "index": index}
    job.message = progress_message(job)
    _save(db, job)


def _newest_from_job(job: SyncJob, account: ConnectedAccount) -> tuple[Optional[str], Optional[datetime]]:
    """Newest ride that actually landed (imported or already known).

    Failed queue items must not advance the watermark — otherwise the next
    delta `after=` skips them forever (common for Strava activities with no GPS).
    """
    ids = list((job.cursor or {}).get("ids") or [])
    newest_id = watermark(account).get("newest_external_id")
    newest_at = parse_dt(watermark(account).get("newest_started_at"))
    for item in ids:
        # Legacy jobs (no synced flag): keep old behaviour. New jobs mark
        # successes True and failures False.
        if "synced" in item and not item.get("synced"):
            continue
        started = parse_dt(item.get("started_at"))
        if started is None:
            continue
        if newest_at is None or started >= newest_at:
            newest_at = started
            newest_id = item.get("external_id") or newest_id
    return newest_id, newest_at


def _complete(db: Session, job: SyncJob, account: ConnectedAccount, *, imported: bool, noop: bool = False) -> None:
    if noop:
        touch_check(account)
        db.add(account)
    job.status = STATUS_COMPLETED
    job.outcome = "completed"
    job.finished_at = _utcnow()
    if job.failed_count and not imported:
        label = provider_label(job.provider)
        job.message = f"{job.failed_count} {label} ride(s) could not be imported"
    elif noop or not imported:
        job.message = f"Up to date · last synced {_ago()}"
    else:
        job.message = progress_message(job)
    db.commit()


def _ago() -> str:
    return "just now"


def _set_message(db: Session, job: SyncJob, message: str) -> None:
    job.message = message
    _save(db, job)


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


def _should_stop(db: Session, job: SyncJob) -> bool:
    """Save progress, then stop here when a pause was asked."""
    _save(db, job)
    held = getattr(job, "job", None)
    if held is not None and held.lease_token and queue.cancel_requested(held):
        job.cancel_requested = True
    if job.cancel_requested or job.status == STATUS_CANCELLING:
        job.status = STATUS_CANCELLED
        job.outcome = "cancelled"
        job.finished_at = _utcnow()
        job.message = "Paused"
        return True
    return False


def _fail(db: Session, job: SyncJob, message: str) -> None:
    job.status = STATUS_FAILED
    job.outcome = "failed"
    job.error_message = message[:2000]
    job.finished_at = _utcnow()
    job.message = message[:200]
    try:
        db.commit()
    except Exception:
        db.rollback()
