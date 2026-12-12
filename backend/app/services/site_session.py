"""Sign-in from learnfromdata.ai (the Ride Map web app, learnfromdata private/rides).

The site signs people in with Google itself; its nginx forwards the verified address to
POST /site/session with SITE_GATEWAY_KEY, never the browser. The rider with that email gets an
ordinary app session. Someone new gets a profile without a Firebase uid: when they later sign in
to the phone app with the same verified email, lfd-account claims it (shared/account/SPEC.md).
"""
from __future__ import annotations

import hmac
from datetime import date
from typing import Optional

from sqlalchemy import func
from sqlalchemy.orm import Session

from app.core.analytics import analytics
from app.core.config import settings
from app.models.profile import Profile


def gateway_allows(key: Optional[str]) -> bool:
    expected = settings.SITE_GATEWAY_KEY or ""
    return bool(expected) and hmac.compare_digest((key or "").encode(), expected.encode())


def normalized_email(raw: Optional[str]) -> Optional[str]:
    email = (raw or "").strip().lower()
    if not email or "@" not in email or len(email) > 255:
        return None
    return email


def site_rider(db: Session, email: str) -> Profile:
    profile = db.query(Profile).filter(func.lower(Profile.email) == email).one_or_none()
    if profile is not None:
        return profile
    profile = Profile(email=email, user=email.split("@")[0], joined_since=date.today())
    db.add(profile)
    db.commit()
    db.refresh(profile)
    analytics.track(profile.id, "signed_up", {"via": "site"})
    return profile
