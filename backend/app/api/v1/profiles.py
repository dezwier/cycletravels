import logging
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.core.dependencies import get_current_profile, get_db
from app.models.profile import Profile as ProfileModel
from app.schemas.profile import Profile, ProfileUpdate
from app.services.profile import get_profile, update_profile

logger = logging.getLogger(__name__)

router = APIRouter()


def _require_self(profile_id: UUID, current: ProfileModel) -> None:
    """A profile (with its email) is only readable and writable by its owner."""
    if current.id != profile_id:
        raise HTTPException(status_code=403, detail="Not your profile")


@router.get("/profiles/{profile_id}", response_model=Profile)
def get_profile_endpoint(
    profile_id: UUID,
    current: ProfileModel = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Get your own profile."""
    _require_self(profile_id, current)
    profile = get_profile(db=db, profile_id=profile_id)
    if not profile:
        raise HTTPException(status_code=404, detail="Profile not found")
    return profile


@router.put("/profiles/{profile_id}", response_model=Profile)
def update_profile_endpoint(
    profile_id: UUID,
    profile_update: ProfileUpdate,
    current: ProfileModel = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Update your own profile. Email and password live in Firebase."""
    _require_self(profile_id, current)
    try:
        return update_profile(db=db, profile_id=profile_id, profile_update=profile_update)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    except Exception as e:
        logger.error(f"Error updating profile {profile_id}: {str(e)}", exc_info=True)
        raise HTTPException(status_code=500, detail="Failed to update profile")

