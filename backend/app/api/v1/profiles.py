from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from app.core.dependencies import get_current_profile, get_db
from app.models.profile import Profile as ProfileModel
from app.core.security import create_access_token
from app.schemas.profile import AuthResponse, Profile, ProfileCreate, ProfileLogin, ProfileUpdate
from app.services.profile import create_profile, get_profile, authenticate_profile, update_profile
from uuid import UUID
import logging

logger = logging.getLogger(__name__)

router = APIRouter()


@router.post("/profiles", response_model=AuthResponse, status_code=201)
def create_profile_endpoint(
    profile: ProfileCreate,
    db: Session = Depends(get_db)
):
    """Create a new profile with email and password"""
    try:
        created = create_profile(db=db, profile=profile)
        return AuthResponse(
            access_token=create_access_token(created.id),
            profile=created,
        )
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    except Exception as e:
        raise HTTPException(status_code=500, detail="Failed to create profile")


@router.post("/profiles/login", response_model=AuthResponse)
def login_profile_endpoint(
    credentials: ProfileLogin,
    db: Session = Depends(get_db)
):
    """Login with email and password"""
    try:
        logger.info(f"Login request received for email: {credentials.email}")
        profile = authenticate_profile(
            db=db, 
            email=credentials.email, 
            password=credentials.password
        )
        if not profile:
            logger.info(f"Login failed: Invalid credentials for email: {credentials.email}")
            raise HTTPException(status_code=401, detail="Invalid email or password")
        logger.info(f"Login successful for email: {credentials.email}, profile_id: {profile.id}")
        return AuthResponse(
            access_token=create_access_token(profile.id),
            profile=profile,
        )
    except HTTPException:
        raise
    except Exception as e:
        # Log the full error for debugging
        logger.error(f"Login error for email {credentials.email}: {str(e)}", exc_info=True)
        # Return generic error message to avoid exposing internal details
        raise HTTPException(status_code=500, detail="An error occurred during login. Please try again later.")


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
    """Update your own profile. Passwords are not changed here."""
    _require_self(profile_id, current)
    profile_update.password = None
    try:
        return update_profile(db=db, profile_id=profile_id, profile_update=profile_update)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    except Exception as e:
        logger.error(f"Error updating profile {profile_id}: {str(e)}", exc_info=True)
        raise HTTPException(status_code=500, detail="Failed to update profile")

