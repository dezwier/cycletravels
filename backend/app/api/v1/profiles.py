from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from app.core.dependencies import get_db
from app.schemas.profile import Profile, ProfileCreate, ProfileLogin
from app.services.profile import create_profile, get_profile, authenticate_profile
from uuid import UUID
import logging

logger = logging.getLogger(__name__)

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
        return profile
    except HTTPException:
        raise
    except Exception as e:
        # Log the full error for debugging
        logger.error(f"Login error for email {credentials.email}: {str(e)}", exc_info=True)
        # Return generic error message to avoid exposing internal details
        raise HTTPException(status_code=500, detail="An error occurred during login. Please try again later.")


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


@router.get("/profiles/check-email/{email}")
def check_email_endpoint(
    email: str,
    db: Session = Depends(get_db)
):
    """Debug endpoint to check if an email exists in the database"""
    from app.services.profile import get_profile_by_email
    
    normalized_email = email.lower().strip()
    profile = get_profile_by_email(db, normalized_email)
    
    if profile:
        return {
            "exists": True,
            "email": profile.email,
            "normalized_email": normalized_email,
            "profile_id": str(profile.id),
            "has_password": bool(profile.hashed_password)
        }
    else:
        return {
            "exists": False,
            "searched_email": normalized_email
        }


@router.post("/profiles/admin/reset-db")
def reset_db_endpoint(
    confirm: str = Query(..., description="Must be 'RESET_DB' to proceed"),
    db: Session = Depends(get_db)
):
    """
    ADMIN ENDPOINT: Reset database - drop all tables except guides and rebuild.
    
    WARNING: This is a destructive operation that cannot be undone!
    
    Usage: POST /api/v1/profiles/admin/reset-db?confirm=RESET_DB
    """
    if confirm != "RESET_DB":
        raise HTTPException(
            status_code=400,
            detail="Confirmation required. Add ?confirm=RESET_DB to proceed."
        )
    
    try:
        from sqlalchemy import text, inspect
        from app.db.session import engine, Base
        from app.db.base import *  # Import all models
        
        inspector = inspect(engine)
        all_tables = inspector.get_table_names()
        
        # Drop all tables except guides
        tables_to_drop = [t for t in all_tables if t != 'guides']
        
        if tables_to_drop:
            logger.warning(f"ADMIN ACTION: Dropping tables: {tables_to_drop}")
            for table in tables_to_drop:
                db.execute(text(f'DROP TABLE IF EXISTS "{table}" CASCADE'))
            db.commit()
        
        # Recreate all tables with new schema
        logger.info("Creating all tables with new schema...")
        Base.metadata.create_all(bind=engine)
        
        logger.warning("ADMIN ACTION: Database reset complete")
        
        return {
            "message": "Database reset complete",
            "dropped_tables": tables_to_drop,
            "recreated_tables": inspector.get_table_names()
        }
        
    except Exception as e:
        logger.error(f"Error resetting database: {e}", exc_info=True)
        db.rollback()
        raise HTTPException(status_code=500, detail=f"Error resetting database: {str(e)}")


@router.delete("/profiles/admin/delete-all")
def delete_all_users_endpoint(
    confirm: str = Query(..., description="Must be 'DELETE_ALL' to proceed"),
    db: Session = Depends(get_db)
):
    """
    ADMIN ENDPOINT: Delete all users from the database.
    
    WARNING: This is a destructive operation that cannot be undone!
    
    Usage: DELETE /api/v1/profiles/admin/delete-all?confirm=DELETE_ALL
    """
    if confirm != "DELETE_ALL":
        raise HTTPException(
            status_code=400,
            detail="Confirmation required. Add ?confirm=DELETE_ALL to proceed."
        )
    
    try:
        from app.models.profile import Profile
        from app.models.guide_profile import GuideProfile
        from app.models.route_profile import RouteProfile
        
        # Get count before deletion
        count = db.query(Profile).count()
        logger.warning(f"ADMIN ACTION: Deleting {count} profile(s) from database")
        
        if count == 0:
            return {
                "message": "No profiles to delete",
                "deleted": 0
            }
        
        # Delete related records first to avoid foreign key constraint violations
        # Delete in correct order to avoid foreign key violations
        guide_profile_count = db.query(GuideProfile).delete()
        route_profile_count = db.query(RouteProfile).delete()
        db.commit()  # Commit related deletions first
        logger.info(f"Deleted {guide_profile_count} guide_profile entries and {route_profile_count} route_profile entries")
        
        # Now delete all profiles in a separate transaction
        deleted = db.query(Profile).delete()
        db.commit()
        
        logger.warning(f"ADMIN ACTION: Successfully deleted {deleted} profile(s)")
        
        return {
            "message": f"Successfully deleted {deleted} profile(s)",
            "deleted": deleted,
            "related_deleted": {
                "guide_profiles": guide_profile_count,
                "route_profiles": route_profile_count
            }
        }
        
    except Exception as e:
        logger.error(f"Error deleting all profiles: {e}", exc_info=True)
        db.rollback()
        raise HTTPException(status_code=500, detail=f"Error deleting profiles: {str(e)}")

