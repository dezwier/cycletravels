"""Sign-in: trade a Firebase ID token for an app session (shared/account/SPEC.md).

The rules live in the shared lfd-account package; this file maps them to profiles.
"""

from datetime import date

from fastapi import APIRouter, Depends, HTTPException, status
from lfd_account import EMAIL_IN_USE, Claims, EmailInUse, InvalidToken, verify_id_token
from lfd_account import sign_in as resolve_sign_in
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.core.dependencies import get_db
from app.core.security import create_access_token
from app.models.profile import Profile
from app.schemas.profile import AuthResponse
from app.services.profile import get_profile_by_email

router = APIRouter(prefix="/auth", tags=["auth"])


class FirebaseLogin(BaseModel):
    id_token: str


def _new_profile(claims: Claims) -> Profile:
    return Profile(
        firebase_uid=claims.uid,
        email=claims.email or f"{claims.uid}@users.cycletravels.invalid",
        user=(claims.email or "rider").split("@")[0],
        full_name=claims.name,
        image_url=claims.picture,
        joined_since=date.today(),
    )


def sign_in(db: Session, claims: Claims) -> Profile:
    """Find the profile of a Firebase user, adopting or creating it."""
    try:
        result = resolve_sign_in(
            claims,
            by_uid=lambda uid: db.query(Profile).filter(Profile.firebase_uid == uid).first(),
            by_email=lambda email: get_profile_by_email(db, email),
            create=_new_profile,
        )
    except EmailInUse:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=EMAIL_IN_USE)
    db.add(result.user)
    db.commit()
    db.refresh(result.user)
    return result.user


@router.post("/firebase", response_model=AuthResponse)
def login_firebase(body: FirebaseLogin, db: Session = Depends(get_db)):
    """Verify the Firebase ID token and return an app session with the profile."""
    try:
        claims = verify_id_token(body.id_token)
    except InvalidToken as error:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(error)) from error
    profile = sign_in(db, claims)
    return AuthResponse(access_token=create_access_token(profile.id), profile=profile)
