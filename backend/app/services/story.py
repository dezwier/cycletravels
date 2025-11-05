from sqlalchemy.orm import Session, joinedload
from app.models.story import Story
from app.models.story_profile import StoryProfile
from app.schemas.story import StoryCreate, StoryUpdate
from app.schemas.story_profile import StoryProfileCreate
from uuid import UUID
from typing import List


def create_story(db: Session, story: StoryCreate) -> Story:
    """Create a new story"""
    db_story = Story(**story.model_dump())
    db.add(db_story)
    db.commit()
    db.refresh(db_story)
    return db_story


def create_story_profile(db: Session, story_profile: StoryProfileCreate) -> StoryProfile:
    """Create a new story_profile association"""
    db_story_profile = StoryProfile(**story_profile.model_dump())
    db.add(db_story_profile)
    db.commit()
    db.refresh(db_story_profile)
    return db_story_profile


def get_story(db: Session, story_id: UUID) -> Story | None:
    """Get a story by ID"""
    return db.query(Story).filter(Story.id == story_id).first()


def get_story_with_author(db: Session, story_id: UUID) -> Story | None:
    """Get a story by ID with author information"""
    return db.query(Story).options(
        joinedload(Story.profiles).joinedload(StoryProfile.profile)
    ).filter(Story.id == story_id).first()


def get_all_stories_with_authors(db: Session) -> List[Story]:
    """Get all stories with their associated profiles (authors)"""
    stories = db.query(Story).options(
        joinedload(Story.profiles).joinedload(StoryProfile.profile)
    ).all()
    return stories


def update_story(db: Session, story_id: UUID, story_update: StoryUpdate) -> Story:
    """Update a story"""
    db_story = get_story(db, story_id)
    if not db_story:
        raise ValueError(f"Story with id {story_id} not found")
    
    update_data = story_update.model_dump(exclude_unset=True)
    for key, value in update_data.items():
        setattr(db_story, key, value)
    
    db.commit()
    db.refresh(db_story)
    return db_story


def delete_story(db: Session, story_id: UUID) -> bool:
    """Delete a story"""
    db_story = get_story(db, story_id)
    if not db_story:
        return False
    
    db.delete(db_story)
    db.commit()
    return True

