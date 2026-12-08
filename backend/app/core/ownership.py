"""Only a rider who owns a story, route or guide may change or delete it.

Ownership is the link table (story_profile, route_profile, guide_profile): a rider linked to
the item owns it. Something nobody owns is a 404 for everyone, so ids can't be probed.
"""
from uuid import UUID

from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.models.guide_profile import GuideProfile
from app.models.profile import Profile
from app.models.route_profile import RouteProfile
from app.models.story_profile import StoryProfile

_LINKS = {
    "story": (StoryProfile, StoryProfile.story_id),
    "route": (RouteProfile, RouteProfile.route_id),
    "guide": (GuideProfile, GuideProfile.guide_id),
}


def require_owner(db: Session, kind: str, item_id: UUID, profile: Profile) -> None:
    """403 unless `profile` owns the item; 404 when nobody does (it doesn't exist)."""
    model, column = _LINKS[kind]
    owners = {row.profile_id for row in db.query(model).filter(column == item_id).all()}
    if not owners:
        raise HTTPException(status_code=404, detail=f"{kind.capitalize()} not found")
    if profile.id not in owners:
        raise HTTPException(status_code=403, detail=f"You can only change your own {kind}s")
