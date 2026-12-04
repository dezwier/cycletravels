"""Firebase Admin: verify ID tokens and delete users.

Credentials come from FIREBASE_SERVICE_ACCOUNT_JSON (the service account key of
the cycletravels-lfd project), else Application Default Credentials.
"""

from __future__ import annotations

import json
import logging
import os
from typing import Any

logger = logging.getLogger(__name__)

_app = None


def firebase_app():
    """The Firebase Admin app, initialised once."""
    global _app
    if _app is not None:
        return _app
    try:
        import firebase_admin
        from firebase_admin import credentials

        if firebase_admin._apps:
            _app = firebase_admin.get_app()
            return _app
        raw = os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
        cred = credentials.Certificate(json.loads(raw)) if raw else None
        _app = firebase_admin.initialize_app(cred) if cred else firebase_admin.initialize_app()
    except Exception as exc:
        logger.exception("Firebase Admin init failed: %s", exc)
        raise ValueError("Firebase is not configured") from exc
    return _app


def verify_firebase_id_token(id_token: str) -> dict[str, Any]:
    """Claims of a valid ID token, or ValueError."""
    from firebase_admin import auth

    firebase_app()
    try:
        decoded = auth.verify_id_token(id_token)
    except auth.ExpiredIdTokenError as exc:
        raise ValueError("Firebase token has expired") from exc
    except Exception as exc:
        logger.warning("Firebase token verification failed: %s", exc)
        raise ValueError("Invalid Firebase token") from exc
    uid = decoded.get("uid")
    if not uid:
        raise ValueError("Firebase token missing uid")
    return {
        "uid": uid,
        "email": (decoded.get("email") or "").strip().lower() or None,
        "email_verified": bool(decoded.get("email_verified")),
        "name": decoded.get("name"),
        "picture": decoded.get("picture"),
    }


def delete_firebase_user(uid: str | None) -> None:
    """Delete the Firebase user; a missing user is fine."""
    if not uid:
        return
    from firebase_admin import auth

    firebase_app()
    try:
        auth.delete_user(uid)
    except auth.UserNotFoundError:
        return
