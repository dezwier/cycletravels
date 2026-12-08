from datetime import datetime, timedelta, timezone
from typing import Any, Optional
from uuid import UUID

from jose import JWTError, jwt

from app.core.config import settings


def create_access_token(profile_id: UUID, extra: Optional[dict[str, Any]] = None) -> str:
    expire = datetime.now(timezone.utc) + timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    payload: dict[str, Any] = {"sub": str(profile_id), "exp": expire}
    if extra:
        payload.update(extra)
    return jwt.encode(payload, settings.SECRET_KEY, algorithm=settings.ALGORITHM)


def decode_token(token: str) -> dict[str, Any]:
    try:
        return jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
    except JWTError as exc:
        raise ValueError("Invalid token") from exc


def decode_session_token(token: str) -> dict[str, Any]:
    """A session token's claims. Tokens made for one purpose (the OAuth state, which travels
    through the browser and the provider in URLs) are not sessions."""
    payload = decode_token(token)
    if payload.get("purpose"):
        raise ValueError("Not a session token")
    return payload
