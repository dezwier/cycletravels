from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from app.core.dependencies import get_db
from app.schemas.story import Story, StoryCreate, StoryUpdate, StoryWithAuthor, AuthorInfo
from app.schemas.story_profile import StoryProfileCreate
from app.services.story import create_story, create_story_profile, get_story_with_author, get_all_stories_with_authors, update_story, delete_story
from uuid import UUID
from typing import List

router = APIRouter()


@router.post("/stories", response_model=Story, status_code=201)
def create_story_endpoint(
    story: StoryCreate,
    profile_id: UUID,
    db: Session = Depends(get_db)
):
    """Create a new story and associate it with a profile"""
    # Create the story
    created_story = create_story(db=db, story=story)
    
    # Create the story_profile association
    story_profile_create = StoryProfileCreate(
        story_id=created_story.id,
        profile_id=profile_id
    )
    create_story_profile(db=db, story_profile=story_profile_create)
    
    return created_story


@router.get("/stories", response_model=List[StoryWithAuthor])
def get_all_stories_endpoint(
    db: Session = Depends(get_db)
):
    """Get all stories with their authors (no authentication required)"""
    stories = get_all_stories_with_authors(db=db)
    
    # Transform to StoryWithAuthor format
    result = []
    for story in stories:
        author = None
        # Get the first profile as author (since it's many-to-many, we take the first one)
        if story.profiles and len(story.profiles) > 0:
            profile = story.profiles[0].profile
            author = AuthorInfo(
                id=profile.id,
                name=profile.user,
                image_url=profile.image_url
            )
        
        story_with_author = StoryWithAuthor(
            id=story.id,
            title=story.title,
            summary=story.summary,
            text=story.text,
            latitude=story.latitude,
            longitude=story.longitude,
            route_id=story.route_id,
            time_updated=story.time_updated,
            image_url=story.image_url,
            author=author
        )
        result.append(story_with_author)
    
    return result


@router.get("/stories/{story_id}", response_model=StoryWithAuthor)
def get_story_endpoint(
    story_id: UUID,
    db: Session = Depends(get_db)
):
    """Get a story by ID with author information"""
    story = get_story_with_author(db=db, story_id=story_id)
    if not story:
        raise HTTPException(status_code=404, detail="Story not found")
    
    # Transform to StoryWithAuthor format
    author = None
    if story.profiles and len(story.profiles) > 0:
        profile = story.profiles[0].profile
        author = AuthorInfo(
            id=profile.id,
            name=profile.user,
            image_url=profile.image_url
        )
    
    return StoryWithAuthor(
        id=story.id,
        title=story.title,
        summary=story.summary,
        text=story.text,
        latitude=story.latitude,
        longitude=story.longitude,
        route_id=story.route_id,
        time_updated=story.time_updated,
        image_url=story.image_url,
        author=author
    )


@router.put("/stories/{story_id}", response_model=Story)
def update_story_endpoint(
    story_id: UUID,
    story_update: StoryUpdate,
    db: Session = Depends(get_db)
):
    """Update a story"""
    try:
        return update_story(db=db, story_id=story_id, story_update=story_update)
    except ValueError as e:
        raise HTTPException(status_code=404, detail=str(e)) from e


@router.delete("/stories/{story_id}", status_code=204)
def delete_story_endpoint(
    story_id: UUID,
    db: Session = Depends(get_db)
):
    """Delete a story"""
    if not delete_story(db=db, story_id=story_id):
        raise HTTPException(status_code=404, detail="Story not found")
    return None

