from uuid import UUID

from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.security import decode_session_token
from app.db.session import SessionLocal
from app.models.profile import Profile
from app.services.profile import get_profile

_bearer = HTTPBearer(auto_error=False)


def get_db():
    """Dependency for getting database session"""
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def get_current_profile(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: Session = Depends(get_db),
) -> Profile:
    if creds is None or not creds.credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Not authenticated",
            headers={"WWW-Authenticate": "Bearer"},
        )
    try:
        payload = decode_session_token(creds.credentials)
        profile_id = payload.get("sub")
        if not profile_id:
            raise ValueError("missing sub")
        profile = get_profile(db, UUID(str(profile_id)))
    except (ValueError, TypeError):
        profile = None
    if profile is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired token",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return profile



def get_current_profile_id_optional(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
) -> UUID | None:
    """The signed-in rider's id from a valid token, else None; never 401 (analytics events
    before sign-in are welcome)."""
    if creds is None or not creds.credentials:
        return None
    try:
        return UUID(str(decode_session_token(creds.credentials).get("sub")))
    except (ValueError, TypeError):
        return None
