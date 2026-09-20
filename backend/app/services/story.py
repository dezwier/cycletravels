from sqlalchemy import desc, func, and_, or_
from sqlalchemy.orm import Session, joinedload, subqueryload
from app.models.story import Story
from app.models.story_profile import StoryProfile
from app.models.user_activity import UserActivity
from app.schemas.story import (
    ActivityAssignFilters,
    AuthorInfo,
    StoryCreate,
    StoryUpdate,
    StoryWithAuthor,
    StoryActivitiesAssign,
)
from app.schemas.story_profile import StoryProfileCreate
from app.services.activity_list import (
    ActivityListFilters,
    apply_filters,
    _canonical_query,
)
from app.services.story_select import (
    DEFAULT_STORY_LIMIT,
    MAX_STORY_LIMIT,
    clamp_story_limit,
    decode_story_cursor,
    encode_story_cursor,
)
from uuid import UUID
from typing import List, Optional, Any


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


def _apply_story_cursor(query: Any, cursor: str) -> Any:
    cursor_updated, cursor_id = decode_story_cursor(cursor)
    if cursor_updated is not None:
        return query.filter(
            or_(
                Story.time_updated < cursor_updated,
                and_(
                    Story.time_updated == cursor_updated,
                    Story.id < cursor_id,
                ),
            )
        )
    return query.filter(Story.id < cursor_id)


def list_stories_with_authors(
    db: Session,
    *,
    limit: Optional[int] = None,
    cursor: Optional[str] = None,
    profile_id: Optional[UUID] = None,
) -> dict:
    limit = clamp_story_limit(limit)
    count_query = db.query(func.count(Story.id))
    if profile_id is not None:
        count_query = count_query.filter(
            Story.profiles.any(StoryProfile.profile_id == profile_id)
        )
    total = count_query.scalar() or 0
    query = db.query(Story).options(
        subqueryload(Story.profiles).joinedload(StoryProfile.profile)
    )
    if profile_id is not None:
        query = query.filter(
            Story.profiles.any(StoryProfile.profile_id == profile_id)
        )
    page_query = query.order_by(desc(Story.time_updated), desc(Story.id))
    if cursor:
        page_query = _apply_story_cursor(page_query, cursor)
    rows = page_query.limit(limit + 1).all()
    next_cursor = None
    if len(rows) > limit:
        last = rows[limit - 1]
        next_cursor = encode_story_cursor(last.time_updated, last.id)
        rows = rows[:limit]
    return {
        "items": [story_to_with_author(story) for story in rows],
        "next_cursor": next_cursor,
        "total": int(total),
    }


def story_to_with_author(story: Story) -> StoryWithAuthor:
    author = None
    if story.profiles:
        profile = story.profiles[0].profile
        author = AuthorInfo(
            id=profile.id,
            name=profile.user,
            image_url=profile.image_url,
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
        route_color=story.route_color,
        author=author,
    )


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


def assign_filters_from_payload(payload: Optional[ActivityAssignFilters]) -> ActivityListFilters:
    if payload is None:
        return ActivityListFilters()
    return ActivityListFilters(
        name=payload.name,
        started_after=payload.started_after,
        started_before=payload.started_before,
        min_distance_m=payload.min_distance_m,
        max_distance_m=payload.max_distance_m,
        min_duration_s=payload.min_duration_s,
        max_duration_s=payload.max_duration_s,
        sport_types=tuple(payload.sport_type or ()),
        story_ids=tuple(payload.story_id or ()),
    )


def profile_owns_story(db: Session, story_id: UUID, profile_id: UUID) -> bool:
    return (
        db.query(StoryProfile)
        .filter(
            StoryProfile.story_id == story_id,
            StoryProfile.profile_id == profile_id,
        )
        .first()
        is not None
    )


def assign_activities_to_story(
    db: Session,
    *,
    story_id: UUID,
    profile_id: UUID,
    payload: StoryActivitiesAssign,
) -> int:
    story = get_story(db, story_id)
    if not story:
        raise LookupError("Story not found")
    if not profile_owns_story(db, story_id, profile_id):
        raise PermissionError("Not your story")

    if payload.select_all:
        filters = assign_filters_from_payload(payload.filters)
        query = apply_filters(_canonical_query(db, profile_id), filters)
        if payload.exclude_ids:
            query = query.filter(~UserActivity.id.in_(payload.exclude_ids))
        rows = query.all()
    else:
        ids = list(dict.fromkeys(payload.activity_ids))
        if not ids:
            raise ValueError("activity_ids required when select_all is false")
        rows = (
            db.query(UserActivity)
            .filter(
                UserActivity.profile_id == profile_id,
                UserActivity.id.in_(ids),
                UserActivity.duplicate_of_id.is_(None),
            )
            .all()
        )
        if len(rows) != len(ids):
            raise ValueError("Some activities were not found")

    for row in rows:
        row.story_id = story_id
    db.commit()
    return len(rows)


def story_map_rows(db: Session, story_id: UUID) -> list[UserActivity]:
    return (
        db.query(UserActivity)
        .options(joinedload(UserActivity.story))
        .filter(
            UserActivity.story_id == story_id,
            UserActivity.duplicate_of_id.is_(None),
            UserActivity.geometry_simplified.isnot(None),
        )
        .order_by(UserActivity.created_at.asc())
        .all()
    )
