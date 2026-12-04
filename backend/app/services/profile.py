from sqlalchemy.orm import Session
from sqlalchemy import func
from app.models.profile import Profile
from app.schemas.profile import ProfileUpdate
from uuid import UUID
import logging

logger = logging.getLogger(__name__)


def get_profile(db: Session, profile_id: UUID) -> Profile | None:
    """Get a profile by ID"""
    return db.query(Profile).filter(Profile.id == profile_id).first()


def get_profile_by_email(db: Session, email: str) -> Profile | None:
    """Get a profile by email (case-insensitive)"""
    # Use case-insensitive search for email
    return db.query(Profile).filter(func.lower(Profile.email) == email.lower()).first()


def update_profile(db: Session, profile_id: UUID, profile_update: ProfileUpdate) -> Profile:
    """Update a profile with the provided fields"""
    profile = get_profile(db=db, profile_id=profile_id)
    if not profile:
        raise ValueError("Profile not found")
    
    # Update fields if provided
    if profile_update.user is not None:
        profile.user = profile_update.user
    
    if profile_update.full_name is not None:
        profile.full_name = profile_update.full_name
    
    if profile_update.bio is not None:
        profile.bio = profile_update.bio
    
    if profile_update.image_url is not None:
        profile.image_url = profile_update.image_url
    
    if profile_update.location is not None:
        profile.location = profile_update.location
    
    # Note: We don't allow updating stats (trips_done, km_ridden, etc.) or joined_since through this endpoint
    # These should be updated through other mechanisms
    
    db.commit()
    db.refresh(profile)
    return profile

