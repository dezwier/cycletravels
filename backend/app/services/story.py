from sqlalchemy import func
from sqlalchemy.orm import Session, joinedload, subqueryload
from app.models.route import Route
from app.models.route_profile import RouteProfile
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
    StoryRoutesAssign,
)
from app.schemas.story_profile import StoryProfileCreate
from app.services.activity_list import (
    ActivityListFilters,
    apply_filters,
    _canonical_query,
    preview_polylines,
)
from app.services.story_select import (
    DEFAULT_STORY_LIMIT,
    MAX_STORY_LIMIT,
    clamp_story_limit,
    encode_story_cursor,
    ranked_story_ids,
    story_comes_after_cursor,
    story_list_sort_key,
    story_preview_from_geometries,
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


def _story_activity_stats_subquery(db: Session) -> Any:
    return (
        db.query(
            UserActivity.story_id.label("story_id"),
            func.max(UserActivity.started_at).label("last_activity_at"),
            func.min(UserActivity.started_at).label("first_activity_at"),
            func.coalesce(func.sum(UserActivity.distance_m), 0).label("distance_m"),
        )
        .filter(
            UserActivity.duplicate_of_id.is_(None),
            UserActivity.story_id.isnot(None),
        )
        .group_by(UserActivity.story_id)
        .subquery()
    )


def _story_route_stats_subquery(db: Session) -> Any:
    return (
        db.query(
            Route.story_id.label("story_id"),
            func.max(Route.created_at).label("last_activity_at"),
            func.min(Route.created_at).label("first_activity_at"),
            func.coalesce(func.sum(Route.distance_m), 0).label("distance_m"),
        )
        .filter(Route.story_id.isnot(None))
        .group_by(Route.story_id)
        .subquery()
    )


def story_activity_aggregates(db: Session, story_id: UUID) -> tuple[Any, Any, Any]:
    stats = _story_activity_stats_subquery(db)
    row = (
        db.query(
            stats.c.last_activity_at,
            stats.c.first_activity_at,
            stats.c.distance_m,
        )
        .filter(stats.c.story_id == story_id)
        .first()
    )
    if row is None:
        return None, None, None
    return row[0], row[1], row[2]


def story_member_aggregates(db: Session, story: Story) -> tuple[Any, Any, Any]:
    stats = (
        _story_route_stats_subquery(db)
        if getattr(story, "kind", "travel") == "planned"
        else _story_activity_stats_subquery(db)
    )
    row = (
        db.query(
            stats.c.last_activity_at,
            stats.c.first_activity_at,
            stats.c.distance_m,
        )
        .filter(stats.c.story_id == story.id)
        .first()
    )
    if row is None:
        return None, None, None
    return row[0], row[1], row[2]


def story_previews_for_ids(
    db: Session, story_ids: list[UUID]
) -> dict[UUID, list[list[list[float]]]]:
    if not story_ids:
        return {}
    rows = (
        db.query(
            UserActivity.story_id,
            UserActivity.geometry_simplified,
            UserActivity.created_at,
        )
        .filter(
            UserActivity.story_id.in_(story_ids),
            UserActivity.duplicate_of_id.is_(None),
            UserActivity.geometry_simplified.isnot(None),
        )
        .order_by(UserActivity.created_at.asc())
        .all()
    )
    grouped: dict[UUID, list[Any]] = {}
    for story_id, geometry, _created_at in rows:
        grouped.setdefault(story_id, []).append(geometry)
    return {
        story_id: story_preview_from_geometries(
            geometries, preview_polylines=preview_polylines
        )
        for story_id, geometries in grouped.items()
    }


def story_route_previews_for_ids(
    db: Session, story_ids: list[UUID]
) -> dict[UUID, list[list[list[float]]]]:
    if not story_ids:
        return {}
    rows = (
        db.query(Route.story_id, Route.geometry_simplified, Route.created_at)
        .filter(
            Route.story_id.in_(story_ids),
            Route.geometry_simplified.isnot(None),
        )
        .order_by(Route.created_at.asc())
        .all()
    )
    grouped: dict[UUID, list[Any]] = {}
    for story_id, geometry, _created_at in rows:
        grouped.setdefault(story_id, []).append(geometry)
    return {
        story_id: story_preview_from_geometries(
            geometries, preview_polylines=preview_polylines
        )
        for story_id, geometries in grouped.items()
    }


def list_stories_with_authors(
    db: Session,
    *,
    limit: Optional[int] = None,
    cursor: Optional[str] = None,
    profile_id: Optional[UUID] = None,
    kind: str = "travel",
) -> dict:
    if kind not in ("travel", "planned"):
        raise ValueError("kind must be travel or planned")
    limit = clamp_story_limit(limit)
    count_query = db.query(func.count(Story.id)).filter(Story.kind == kind)
    if profile_id is not None:
        count_query = count_query.filter(
            Story.profiles.any(StoryProfile.profile_id == profile_id)
        )
    total = count_query.scalar() or 0
    last_activity = (
        _story_route_stats_subquery(db)
        if kind == "planned"
        else _story_activity_stats_subquery(db)
    )
    query = (
        db.query(
            Story,
            last_activity.c.last_activity_at,
            last_activity.c.first_activity_at,
            last_activity.c.distance_m,
        )
        .options(subqueryload(Story.profiles).joinedload(StoryProfile.profile))
        .outerjoin(last_activity, last_activity.c.story_id == Story.id)
    )
    query = query.filter(Story.kind == kind)
    if profile_id is not None:
        query = query.filter(
            Story.profiles.any(StoryProfile.profile_id == profile_id)
        )
    pairs = list(query.all())
    pairs.sort(
        key=lambda item: story_list_sort_key(
            item[0].sort_order, item[1], item[0].id
        )
    )
    if cursor:
        pairs = [
            item
            for item in pairs
            if story_comes_after_cursor(
                item[0].sort_order, item[1], item[0].id, cursor
            )
        ]
    next_cursor = None
    if len(pairs) > limit:
        last = pairs[limit - 1]
        next_cursor = encode_story_cursor(last[0].sort_order, last[1], last[0].id)
        pairs = pairs[:limit]
    ids = [story.id for story, *_ in pairs]
    previews = (
        story_route_previews_for_ids(db, ids)
        if kind == "planned"
        else story_previews_for_ids(db, ids)
    )
    return {
        "items": [
            story_to_with_author(
                story,
                last_activity_at=last_at,
                first_activity_at=first_at,
                distance_m=distance_m,
                preview=previews.get(story.id, []),
            )
            for story, last_at, first_at, distance_m in pairs
        ],
        "next_cursor": next_cursor,
        "total": int(total),
    }


def story_to_with_author(
    story: Story,
    *,
    last_activity_at: Optional[Any] = None,
    first_activity_at: Optional[Any] = None,
    distance_m: Optional[Any] = None,
    preview: Optional[list[list[list[float]]]] = None,
) -> StoryWithAuthor:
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
        kind=getattr(story, "kind", None) or "travel",
        author=author,
        sort_order=getattr(story, "sort_order", None),
        last_activity_at=last_activity_at,
        first_activity_at=first_activity_at,
        distance_m=None if distance_m is None else float(distance_m),
        preview=preview or [],
    )


def reorder_stories(db: Session, ids: list[UUID]) -> None:
    existing = {row[0] for row in db.query(Story.id).all()}
    ranks = ranked_story_ids(ids, existing)
    stories = db.query(Story).filter(Story.id.in_(ids)).all()
    by_id = {story.id: story for story in stories}
    for story_id, index in ranks:
        by_id[story_id].sort_order = index
    db.commit()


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
    if getattr(story, "kind", "travel") == "planned":
        raise ValueError("Rides belong on a travel")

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


def assign_routes_to_story(
    db: Session,
    *,
    story_id: UUID,
    profile_id: UUID,
    payload: StoryRoutesAssign,
) -> int:
    from app.services.route_gpx import list_profile_gpx_routes

    story = get_story(db, story_id)
    if not story:
        raise LookupError("Story not found")
    if not profile_owns_story(db, story_id, profile_id):
        raise PermissionError("Not your story")
    if getattr(story, "kind", "travel") != "planned":
        raise ValueError("Routes belong on a planned travel")

    if payload.select_all:
        rows = list_profile_gpx_routes(db, profile_id)
        excluded = set(payload.exclude_ids)
        rows = [row for row in rows if row.id not in excluded]
    else:
        ids = list(dict.fromkeys(payload.route_ids))
        if not ids:
            raise ValueError("route_ids required when select_all is false")
        owned = db.query(RouteProfile.route_id).filter(
            RouteProfile.profile_id == profile_id,
            RouteProfile.route_id.in_(ids),
        )
        rows = (
            db.query(Route)
            .filter(Route.id.in_(owned), Route.gpx_storage_key.isnot(None))
            .all()
        )
        if len(rows) != len(ids):
            raise ValueError("Some routes were not found")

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
