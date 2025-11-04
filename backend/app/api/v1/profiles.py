from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from app.core.dependencies import get_db
from app.schemas.profile import Profile, ProfileCreate, ProfileLogin
from app.services.profile import create_profile, get_profile, authenticate_profile
from uuid import UUID

router = APIRouter()


@router.post("/profiles", response_model=Profile, status_code=201)
def create_profile_endpoint(
    profile: ProfileCreate,
    db: Session = Depends(get_db)
):
    """Create a new profile with email and password"""
    try:
        return create_profile(db=db, profile=profile)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    except Exception as e:
        raise HTTPException(status_code=500, detail="Failed to create profile")


@router.post("/profiles/login", response_model=Profile)
def login_profile_endpoint(
    credentials: ProfileLogin,
    db: Session = Depends(get_db)
):
    """Login with email and password"""
    profile = authenticate_profile(
        db=db, 
        email=credentials.email, 
        password=credentials.password
    )
    if not profile:
        raise HTTPException(status_code=401, detail="Invalid email or password")
    return profile


@router.get("/profiles/{profile_id}", response_model=Profile)
def get_profile_endpoint(
    profile_id: UUID,
    db: Session = Depends(get_db)
):
    """Get a profile by ID"""
    profile = get_profile(db=db, profile_id=profile_id)
    if not profile:
        raise HTTPException(status_code=404, detail="Profile not found")
    return profile

