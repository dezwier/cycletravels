from sqlalchemy.orm import Session
from sqlalchemy import func
from app.models.profile import Profile
from app.schemas.profile import ProfileCreate, ProfileUpdate
from app.core.security import get_password_hash, verify_password
from uuid import UUID
from datetime import date
import logging

logger = logging.getLogger(__name__)


def create_profile(db: Session, profile: ProfileCreate) -> Profile:
    """Create a new profile with hashed password and default values"""
    # Normalize email to lowercase for consistency
    normalized_email = profile.email.lower().strip()
    
    # Check if email already exists
    existing_profile = get_profile_by_email(db, normalized_email)
    if existing_profile:
        raise ValueError("Email already registered")
    
    # Create profile with minimal required fields
    db_profile = Profile(
        email=normalized_email,
        hashed_password=get_password_hash(profile.password.strip()),
        user=normalized_email.split("@")[0],  # Default user from email username
        full_name=None,
        joined_since=date.today(),
        trips_done=0,
        km_ridden=0.0,
        elevation_done=0.0,
        countries_done=0,
        days_ridden=0,
        tiles_done=0,
        location=None,
    )
    db.add(db_profile)
    db.commit()
    db.refresh(db_profile)
    return db_profile


def get_profile(db: Session, profile_id: UUID) -> Profile | None:
    """Get a profile by ID"""
    return db.query(Profile).filter(Profile.id == profile_id).first()


def get_profile_by_email(db: Session, email: str) -> Profile | None:
    """Get a profile by email (case-insensitive)"""
    # Use case-insensitive search for email
    return db.query(Profile).filter(func.lower(Profile.email) == email.lower()).first()


def authenticate_profile(db: Session, email: str, password: str) -> Profile | None:
    """Authenticate a profile with email and password"""
    try:
        # Normalize email (trim whitespace and lowercase)
        normalized_email = email.lower().strip()
        
        logger.info(f"Login attempt for email: {normalized_email}")
        profile = get_profile_by_email(db, normalized_email)
        if not profile:
            logger.info(f"Login failed: Profile not found for email: {normalized_email}")
            return None
        
        # Check if profile has a valid hashed_password
        if not profile.hashed_password:
            logger.warning(f"Login failed: Profile found but has no hashed_password for email: {normalized_email}")
            return None
        
        # Try password verification with trimmed password first (for new accounts)
        # Then try without trimming (for old accounts that might have been stored with spaces)
        normalized_password = password.strip()
        password_valid = False
        
        try:
            # Try with trimmed password first (most common case)
            password_valid = verify_password(normalized_password, profile.hashed_password)
            if password_valid:
                logger.info(f"Login successful for email: {normalized_email}")
                return profile
            
            # If trimmed password doesn't work, try without trimming (for backwards compatibility)
            # This handles cases where passwords were stored with intentional leading/trailing spaces
            if normalized_password != password:
                logger.info(f"Trying password verification without trimming for email: {normalized_email}")
                password_valid = verify_password(password, profile.hashed_password)
                if password_valid:
                    logger.info(f"Login successful for email: {normalized_email} (with untrimmed password)")
                    return profile
            
            logger.info(f"Login failed: Password verification failed for email: {normalized_email}")
            return None
            
        except Exception as e:
            # If password verification fails (e.g., invalid hash format),
            # treat it as authentication failure rather than raising an error
            logger.warning(f"Login failed: Password verification exception for email {normalized_email}: {str(e)}")
            return None
            
    except Exception as e:
        # For database errors or other critical issues, re-raise
        # This will be caught by the endpoint handler
        logger.error(f"Authentication error for email {email}: {str(e)}", exc_info=True)
        raise Exception(f"Authentication error: {str(e)}")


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
    
    if profile_update.email is not None:
        # Normalize email to lowercase for consistency
        normalized_email = profile_update.email.lower().strip()
        # Check if email already exists for another profile
        existing_profile = get_profile_by_email(db, normalized_email)
        if existing_profile and existing_profile.id != profile_id:
            raise ValueError("Email already registered")
        profile.email = normalized_email
    
    if profile_update.password is not None:
        profile.hashed_password = get_password_hash(profile_update.password.strip())
    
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

