"""Sign-in: POST /auth/firebase trades a Firebase ID token for an app session.

The route and its rules are the shared lfd-account (learnfromdata shared/account/SPEC.md);
Cycle Travels only says how a new profile starts and what the response holds.
"""

from datetime import date

from lfd_account import Claims, firebase_router

from app.core.analytics import analytics
from app.core.dependencies import get_db
from app.core.security import create_access_token
from app.models.profile import Profile
from app.schemas.profile import AuthResponse


def _new_profile(db, claims: Claims, body) -> Profile:
    return Profile(
        firebase_uid=claims.uid,
        email=claims.email or f"{claims.uid}@users.cycletravels.invalid",
        user=(claims.email or "rider").split("@")[0],
        full_name=claims.name,
        image_url=claims.picture,
        joined_since=date.today(),
    )


def _after_create(_db, profile: Profile) -> None:
    analytics.track(profile.id, "signed_up")


router = firebase_router(
    model=Profile,
    get_session=get_db,
    create=_new_profile,
    respond=lambda db, profile: AuthResponse(access_token=create_access_token(profile.id), profile=profile),
    response_model=AuthResponse,
    after_create=_after_create,
)
