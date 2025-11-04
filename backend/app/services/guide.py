from sqlalchemy.orm import Session, joinedload
from app.models.guide import Guide
from app.models.guide_profile import GuideProfile
from app.models.profile import Profile
from app.schemas.guide import GuideCreate, GuideUpdate
from app.schemas.guide_profile import GuideProfileCreate
from uuid import UUID
from typing import List


def create_guide(db: Session, guide: GuideCreate) -> Guide:
    """Create a new guide"""
    db_guide = Guide(**guide.model_dump())
    db.add(db_guide)
    db.commit()
    db.refresh(db_guide)
    return db_guide


def create_guide_profile(db: Session, guide_profile: GuideProfileCreate) -> GuideProfile:
    """Create a new guide_profile association"""
    db_guide_profile = GuideProfile(**guide_profile.model_dump())
    db.add(db_guide_profile)
    db.commit()
    db.refresh(db_guide_profile)
    return db_guide_profile


def get_guide(db: Session, guide_id: UUID) -> Guide | None:
    """Get a guide by ID"""
    return db.query(Guide).filter(Guide.id == guide_id).first()


def get_guide_with_author(db: Session, guide_id: UUID) -> Guide | None:
    """Get a guide by ID with author information"""
    return db.query(Guide).options(
        joinedload(Guide.profiles).joinedload(GuideProfile.profile)
    ).filter(Guide.id == guide_id).first()


def get_all_guides_with_authors(db: Session) -> List[Guide]:
    """Get all guides with their associated profiles (authors)"""
    guides = db.query(Guide).options(
        joinedload(Guide.profiles).joinedload(GuideProfile.profile)
    ).all()
    return guides


def update_guide(db: Session, guide_id: UUID, guide_update: GuideUpdate) -> Guide | None:
    """Update a guide by ID"""
    guide = get_guide(db=db, guide_id=guide_id)
    if not guide:
        return None
    
    # Update only provided fields
    update_data = guide_update.model_dump(exclude_unset=True)
    for field, value in update_data.items():
        setattr(guide, field, value)
    
    db.commit()
    db.refresh(guide)
    return guide


def delete_guide(db: Session, guide_id: UUID) -> bool:
    """Delete a guide by ID"""
    guide = get_guide(db=db, guide_id=guide_id)
    if not guide:
        return False
    db.delete(guide)
    db.commit()
    return True

