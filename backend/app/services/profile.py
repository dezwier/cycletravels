from sqlalchemy.orm import Session
from app.models.profile import Profile
from app.schemas.profile import ProfileCreate
from app.core.security import get_password_hash, verify_password
from uuid import UUID
from datetime import date


def create_profile(db: Session, profile: ProfileCreate) -> Profile:
    """Create a new profile with hashed password and default values"""
    # Check if email already exists
    existing_profile = get_profile_by_email(db, profile.email)
    if existing_profile:
        raise ValueError("Email already registered")
    
    # Create profile with minimal required fields
    db_profile = Profile(
        email=profile.email,
        hashed_password=get_password_hash(profile.password),
        name=profile.email.split("@")[0],  # Default name from email username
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
    """Get a profile by email"""
    return db.query(Profile).filter(Profile.email == email).first()


def authenticate_profile(db: Session, email: str, password: str) -> Profile | None:
    """Authenticate a profile with email and password"""
    profile = get_profile_by_email(db, email)
    if not profile:
        return None
    if not verify_password(password, profile.hashed_password):
        return None
    return profile

