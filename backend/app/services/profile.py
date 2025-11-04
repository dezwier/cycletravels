from sqlalchemy.orm import Session
from sqlalchemy import func
from app.models.profile import Profile
from app.schemas.profile import ProfileCreate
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
        name=normalized_email.split("@")[0],  # Default name from email username
        joined_since=date.today(),
        trips_done=0,
        km_ridden=0.0,
        elevation_done=0.0,
        countries_done=0,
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
            # Check password length for debugging
            password_bytes = normalized_password.encode('utf-8')
            if len(password_bytes) > 72:
                logger.warning(
                    f"Password for {normalized_email} is {len(password_bytes)} bytes, "
                    f"will be truncated to 72 bytes for bcrypt"
                )
            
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
            
        except ValueError as e:
            # Handle bcrypt-specific errors (like password too long)
            error_msg = str(e)
            if "password cannot be longer than 72 bytes" in error_msg:
                logger.error(
                    f"Login failed: Password too long for bcrypt (email: {normalized_email}, "
                    f"password length: {len(password.encode('utf-8'))} bytes). "
                    f"This should be handled by truncation - check password storage."
                )
            else:
                logger.warning(f"Login failed: Password verification ValueError for email {normalized_email}: {error_msg}")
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

