"""POST /site/session: the Ride Map on learnfromdata.ai gets an app session for the rider its
login names (app/services/site_session.py). Only the site's nginx holds SITE_GATEWAY_KEY."""
from fastapi import APIRouter, Depends, Header, HTTPException
from sqlalchemy.orm import Session

from app.core.dependencies import get_db
from app.core.security import create_access_token
from app.schemas.profile import AuthResponse
from app.services.site_session import gateway_allows, normalized_email, site_rider

router = APIRouter(prefix="/site", tags=["site"])


@router.post("/session", response_model=AuthResponse)
def site_session(
    x_site_gateway_key: str | None = Header(None),
    x_user_email: str | None = Header(None),
    db: Session = Depends(get_db),
):
    if not gateway_allows(x_site_gateway_key):
        raise HTTPException(status_code=403, detail="Not the site gateway")
    email = normalized_email(x_user_email)
    if email is None:
        raise HTTPException(status_code=401, detail="Not signed in")
    profile = site_rider(db, email)
    return AuthResponse(access_token=create_access_token(profile.id), profile=profile)
