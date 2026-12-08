from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import RedirectResponse
from sqlalchemy.orm import Session

from app.core.analytics import analytics
from app.core.config import settings
from app.core.crypto import encrypt_secret
from app.core.dependencies import get_current_profile, get_db
from app.core.security import create_access_token, decode_token
from app.models.connected_account import ConnectedAccount
from app.models.profile import Profile
from app.models.user_activity import UserActivity
from app.schemas.activity import (
    AuthorizeResponse,
    ConnectedAccountOut,
    IntegrationsResponse,
    IntegrationStatus,
    SyncJobOut,
)
from app.services.ingest_queue import ingest_job
from app.services.providers import CLIENT_PROVIDERS, OAUTH_PROVIDERS, get_provider
from app.services.providers.base import ProviderNotConfigured
from app.services.sync_modes import (
    MODE_BACKFILL,
    MODE_DELTA,
    PRIORITY_AUTO,
    PRIORITY_MANUAL,
    VALID_MODES,
)
from app.services.sync_queue import (
    enqueue_connected_checks,
    enqueue_sync,
    job_to_dict,
    latest_jobs_by_provider,
    request_cancel,
)
from app.services.sync_watermark import needs_backfill

router = APIRouter()


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _public_base(request: Request) -> str:
    if settings.PUBLIC_BASE_URL:
        return settings.PUBLIC_BASE_URL.rstrip("/")
    return str(request.base_url).rstrip("/")


def _callback_uri(request: Request, provider: str) -> str:
    return f"{_public_base(request)}{settings.API_V1_STR}/integrations/{provider}/callback"


def _deep_link(provider: str, ok: bool, error: Optional[str] = None) -> str:
    scheme = settings.APP_DEEP_LINK_SCHEME
    if ok:
        return f"{scheme}://oauth/{provider}?ok=1"
    detail = error or "oauth_failed"
    return f"{scheme}://oauth/{provider}?ok=0&error={detail}"


def _account_out(
    db: Session, profile_id: UUID, provider: str, account: Optional[ConnectedAccount]
) -> ConnectedAccountOut:
    configured = True
    if provider not in ("upload", *CLIENT_PROVIDERS):
        try:
            configured = get_provider(provider).is_configured
        except ProviderNotConfigured:
            configured = False
    ride_count = (
        db.query(UserActivity)
        .filter(
            UserActivity.profile_id == profile_id,
            UserActivity.provider == provider,
        )
        .count()
    )
    return ConnectedAccountOut(
        provider=provider,
        connected=account is not None,
        configured=configured,
        display_name=account.display_name if account else None,
        last_synced_at=account.last_synced_at if account else None,
        ride_count=ride_count,
    )


def _job_out(job) -> Optional[SyncJobOut]:
    if job is None:
        return None
    data = job_to_dict(job)
    return SyncJobOut(**data)


@router.get("/integrations", response_model=IntegrationsResponse)
def list_integrations(
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    accounts = {
        row.provider: row
        for row in db.query(ConnectedAccount).filter(ConnectedAccount.profile_id == profile.id)
    }
    jobs = latest_jobs_by_provider(db, profile.id)
    providers = list(OAUTH_PROVIDERS) + ["upload"] + list(CLIENT_PROVIDERS)
    integrations = []
    for provider in providers:
        job = _job_out(jobs.get(provider))
        if provider in CLIENT_PROVIDERS:
            queued = ingest_job(db, profile.id, provider)
            if queued is not None:
                job = queued
        integrations.append(
            IntegrationStatus(
                account=_account_out(db, profile.id, provider, accounts.get(provider)),
                job=job,
            )
        )
    return IntegrationsResponse(integrations=integrations)


@router.get("/integrations/{provider}/authorize", response_model=AuthorizeResponse)
def authorize_provider(
    provider: str,
    request: Request,
    profile: Profile = Depends(get_current_profile),
):
    if provider not in OAUTH_PROVIDERS:
        raise HTTPException(status_code=404, detail="Unknown provider")
    impl = get_provider(provider)
    if not impl.is_configured:
        return AuthorizeResponse(url="", configured=False)
    state = create_access_token(
        profile.id,
        extra={
            "purpose": "oauth",
            "provider": provider,
            "exp": datetime.now(timezone.utc) + timedelta(minutes=15),
        },
    )
    url = impl.authorize_url(state, _callback_uri(request, provider))
    return AuthorizeResponse(url=url, configured=True)


@router.get("/integrations/{provider}/callback")
def oauth_callback(
    provider: str,
    request: Request,
    code: Optional[str] = None,
    state: Optional[str] = None,
    error: Optional[str] = None,
    db: Session = Depends(get_db),
):
    if provider not in OAUTH_PROVIDERS:
        return RedirectResponse(_deep_link(provider, False, "unknown_provider"))
    if error or not code or not state:
        return RedirectResponse(_deep_link(provider, False, error or "missing_code"))
    try:
        payload = decode_token(state)
        if payload.get("purpose") != "oauth" or payload.get("provider") != provider:
            raise ValueError("bad state")
        profile_id = UUID(str(payload["sub"]))
    except (ValueError, KeyError, TypeError):
        return RedirectResponse(_deep_link(provider, False, "invalid_state"))

    impl = get_provider(provider)
    try:
        tokens = impl.exchange_code(code, _callback_uri(request, provider))
    except Exception:
        return RedirectResponse(_deep_link(provider, False, "token_exchange"))

    account = (
        db.query(ConnectedAccount)
        .filter(ConnectedAccount.profile_id == profile_id, ConnectedAccount.provider == provider)
        .first()
    )
    if account is None:
        account = ConnectedAccount(id=uuid4(), profile_id=profile_id, provider=provider)
        db.add(account)
    account.access_token_encrypted = encrypt_secret(tokens.access_token)
    account.refresh_token_encrypted = (
        encrypt_secret(tokens.refresh_token) if tokens.refresh_token else None
    )
    account.token_expires_at = tokens.expires_at
    account.scopes = tokens.scopes
    account.external_user_id = tokens.external_user_id
    account.display_name = tokens.display_name
    account.updated_at = _utcnow()
    db.commit()
    enqueue_sync(
        db,
        profile_id,
        provider,
        mode=MODE_BACKFILL if needs_backfill(account) else MODE_DELTA,
        priority=PRIORITY_AUTO,
        force=True,
    )
    analytics.track(profile_id, "account_connected", {"provider": provider})
    return RedirectResponse(_deep_link(provider, True))


@router.post("/integrations/refresh")
def refresh_integrations(
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    jobs = enqueue_connected_checks(db, profile.id, priority=PRIORITY_AUTO)
    return {"jobs": [job_to_dict(job) for job in jobs]}


@router.post("/integrations/{provider}/sync")
def start_sync(
    provider: str,
    mode: Optional[str] = None,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    if provider not in OAUTH_PROVIDERS:
        raise HTTPException(status_code=404, detail="Unknown provider")
    impl = get_provider(provider)
    if not impl.is_configured:
        raise HTTPException(status_code=400, detail=f"{provider} API is not configured")
    account = (
        db.query(ConnectedAccount)
        .filter(ConnectedAccount.profile_id == profile.id, ConnectedAccount.provider == provider)
        .first()
    )
    if account is None:
        raise HTTPException(status_code=400, detail=f"Connect {provider} first")
    chosen = mode if mode in VALID_MODES else MODE_DELTA
    if chosen == MODE_BACKFILL:
        chosen = MODE_BACKFILL
    job = enqueue_sync(
        db,
        profile.id,
        provider,
        mode=chosen,
        priority=PRIORITY_MANUAL,
        force=True,
    )
    return job_to_dict(job)


@router.post("/integrations/{provider}/cancel")
def cancel_sync(
    provider: str,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    job = request_cancel(db, profile.id, provider)
    if job is None:
        raise HTTPException(status_code=404, detail="No active sync")
    return job_to_dict(job)


@router.delete("/integrations/{provider}")
def disconnect_provider(
    provider: str,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    if provider not in OAUTH_PROVIDERS and provider not in CLIENT_PROVIDERS:
        raise HTTPException(status_code=404, detail="Unknown provider")
    account = (
        db.query(ConnectedAccount)
        .filter(ConnectedAccount.profile_id == profile.id, ConnectedAccount.provider == provider)
        .first()
    )
    if account is None:
        raise HTTPException(status_code=404, detail="Not connected")
    db.delete(account)
    db.commit()
    return {"disconnected": True, "provider": provider}


@router.post("/integrations/apple_health")
def connect_apple_health(
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    account = (
        db.query(ConnectedAccount)
        .filter(
            ConnectedAccount.profile_id == profile.id,
            ConnectedAccount.provider == "apple_health",
        )
        .first()
    )
    if account is None:
        account = ConnectedAccount(
            id=uuid4(),
            profile_id=profile.id,
            provider="apple_health",
        )
        db.add(account)
        analytics.track(profile.id, "account_connected", {"provider": "apple_health"})
    account.external_user_id = "healthkit"
    account.display_name = "Apple Health"
    account.scopes = "workout,heartrate,cycling_power,workout_route"
    account.updated_at = _utcnow()
    db.commit()
    db.refresh(account)
    return _account_out(db, profile.id, "apple_health", account)
