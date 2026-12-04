"""Sign-in: trade a Firebase ID token for an app session (shared/account/SPEC.md)."""

import logging
from datetime import date

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.core.dependencies import get_db
from app.core.firebase_auth import verify_firebase_id_token
from app.core.security import create_access_token
from app.models.profile import Profile
from app.schemas.profile import AuthResponse
from app.services.profile import get_profile_by_email

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/auth", tags=["auth"])

EMAIL_IN_USE = {
    "code": "email_in_use",
    "message": "This email already belongs to another account. Sign in with that account instead.",
}


class FirebaseLogin(BaseModel):
    id_token: str


def _sync_verified_email(db: Session, profile: Profile, email: str | None, verified: bool) -> None:
    """A verified Firebase email is the profile email: this is how email changes arrive."""
    if not email or not verified or (profile.email or "").lower() == email:
        return
    owner = get_profile_by_email(db, email)
    if owner is not None and owner.id != profile.id:
        logger.warning("Verified email of %s belongs to %s; not synced", profile.id, owner.id)
        return
    profile.email = email


def sign_in(db: Session, claims: dict) -> Profile:
    """Find the profile of a Firebase user, claiming or creating it."""
    uid = claims["uid"]
    email = claims.get("email")
    verified = claims.get("email_verified", False)

    profile = db.query(Profile).filter(Profile.firebase_uid == uid).first()
    if profile is None and email:
        existing = get_profile_by_email(db, email)
        if existing is not None:
            # A profile from before Firebase (no uid yet) is claimed when the
            # token proves the email; any other clash is a different account.
            if existing.firebase_uid is not None or not verified:
                raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=EMAIL_IN_USE)
            existing.firebase_uid = uid
            profile = existing

    if profile is None:
        profile = Profile(
            firebase_uid=uid,
            email=email or f"{uid}@users.cycletravels.invalid",
            user=(email or "rider").split("@")[0],
            full_name=claims.get("name"),
            image_url=claims.get("picture"),
            joined_since=date.today(),
        )
        db.add(profile)
    else:
        _sync_verified_email(db, profile, email, verified)

    db.commit()
    db.refresh(profile)
    return profile


@router.post("/firebase", response_model=AuthResponse)
def login_firebase(body: FirebaseLogin, db: Session = Depends(get_db)):
    """Verify the Firebase ID token and return an app session with the profile."""
    try:
        claims = verify_firebase_id_token(body.id_token)
    except ValueError as error:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(error)) from error
    profile = sign_in(db, claims)
    return AuthResponse(access_token=create_access_token(profile.id), profile=profile)
