from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.dependencies import get_db
from app.services.webhook_inbox import record_strava_event

router = APIRouter()


def _verify_token() -> str:
    return settings.STRAVA_WEBHOOK_VERIFY_TOKEN or settings.SECRET_KEY


@router.get("/webhooks/strava")
def strava_webhook_challenge(
    hub_mode: str = Query(None, alias="hub.mode"),
    hub_challenge: str = Query(None, alias="hub.challenge"),
    hub_verify_token: str = Query(None, alias="hub.verify_token"),
):
    if hub_mode != "subscribe" or not hub_challenge:
        raise HTTPException(status_code=400, detail="Invalid webhook challenge")
    if hub_verify_token != _verify_token():
        raise HTTPException(status_code=403, detail="Invalid verify token")
    return {"hub.challenge": hub_challenge}


@router.post("/webhooks/strava")
async def strava_webhook_event(request: Request, db: Session = Depends(get_db)):
    try:
        payload = await request.json()
    except Exception:
        raise HTTPException(status_code=400, detail="Invalid JSON")
    if not isinstance(payload, dict) or payload.get("object_id") is None:
        return {"ok": True}
    record_strava_event(db, payload)
    return {"ok": True}
