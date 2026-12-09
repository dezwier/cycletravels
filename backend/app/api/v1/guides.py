from typing import List
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from lfd_account import resolve_avatar
from sqlalchemy.orm import Session

from app.core.dependencies import get_current_profile, get_db
from app.core.ownership import require_owner
from app.models.profile import Profile
from app.schemas.guide import AuthorInfo, Guide, GuideCreate, GuideUpdate, GuideWithAuthor
from app.schemas.guide_profile import GuideProfileCreate
from app.services.guide import (
    create_guide,
    create_guide_profile,
    delete_guide,
    get_all_guides_with_authors,
    get_guide_with_author,
    update_guide,
)

router = APIRouter()


@router.post("/guides", response_model=Guide, status_code=201)
def create_guide_endpoint(
    guide: GuideCreate,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    profile_id = profile.id  # the signed-in rider; an old app's `profile_id` is ignored
    """Create a new guide and associate it with a profile"""
    # Create the guide
    created_guide = create_guide(db=db, guide=guide)

    # Create the guide_profile association
    guide_profile_create = GuideProfileCreate(
        guide_id=created_guide.id,
        profile_id=profile_id
    )
    create_guide_profile(db=db, guide_profile=guide_profile_create)

    return created_guide


@router.get("/guides", response_model=List[GuideWithAuthor])
def get_all_guides_endpoint(
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """The signed-in rider's own guides: nobody sees another rider's."""
    guides = [
        guide for guide in get_all_guides_with_authors(db=db)
        if any(link.profile_id == profile.id for link in guide.profiles)
    ]

    # Transform to GuideWithAuthor format
    result = []
    for guide in guides:
        author = None
        # Get the first profile as author (since it's many-to-many, we take the first one)
        if guide.profiles and len(guide.profiles) > 0:
            profile = guide.profiles[0].profile
            author = AuthorInfo(
                id=profile.id,
                name=profile.user,
                avatar=resolve_avatar(profile.avatar, profile.id),
            )

        guide_with_author = GuideWithAuthor(
            id=guide.id,
            title=guide.title,
            summary=guide.summary,
            text=guide.text,
            time_updated=guide.time_updated,
            image_url=guide.image_url,
            author=author
        )
        result.append(guide_with_author)

    return result


@router.get("/guides/{guide_id}", response_model=GuideWithAuthor)
def get_guide_endpoint(
    guide_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """One of the signed-in rider's own guides, with author information"""
    require_owner(db, "guide", guide_id, profile)
    guide = get_guide_with_author(db=db, guide_id=guide_id)
    if not guide:
        raise HTTPException(status_code=404, detail="Guide not found")

    # Transform to GuideWithAuthor format
    author = None
    if guide.profiles and len(guide.profiles) > 0:
        profile = guide.profiles[0].profile
        author = AuthorInfo(
            id=profile.id,
            name=profile.user,
            avatar=resolve_avatar(profile.avatar, profile.id),
        )

    return GuideWithAuthor(
        id=guide.id,
        title=guide.title,
        summary=guide.summary,
        text=guide.text,
        time_updated=guide.time_updated,
        image_url=guide.image_url,
        author=author
    )


@router.put("/guides/{guide_id}", response_model=Guide)
def update_guide_endpoint(
    guide_id: UUID,
    guide_update: GuideUpdate,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Update a guide by ID"""
    require_owner(db, "guide", guide_id, profile)
    updated_guide = update_guide(db=db, guide_id=guide_id, guide_update=guide_update)
    if not updated_guide:
        raise HTTPException(status_code=404, detail="Guide not found")
    return updated_guide


@router.delete("/guides/{guide_id}", status_code=204)
def delete_guide_endpoint(
    guide_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Delete a guide by ID"""
    require_owner(db, "guide", guide_id, profile)
    deleted = delete_guide(db=db, guide_id=guide_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Guide not found")
    return None

