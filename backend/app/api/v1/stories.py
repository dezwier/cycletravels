from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app.core.analytics import analytics
from app.core.dependencies import get_current_profile, get_db
from app.core.ownership import require_owner
from app.models.profile import Profile
from app.schemas.activity import ActivityListResponse, RidePeriodStats
from app.schemas.story import (
    Story,
    StoryActivitiesAssign,
    StoryActivitiesAssignResult,
    StoryCreate,
    StoryListResponse,
    StoryOrderUpdate,
    StoryRoutesAssign,
    StoryUpdate,
    StoryWithAuthor,
)
from app.schemas.story_profile import StoryProfileCreate
from app.services.activity_list import DEFAULT_LIMIT, MAX_LIMIT, list_story_activities
from app.services.activity_map import feature_collection
from app.services.activity_stats import get_planned_story_stats, get_story_stats
from app.services.route_gpx import list_story_routes, story_route_features
from app.services.story import (
    DEFAULT_STORY_LIMIT,
    MAX_STORY_LIMIT,
    assign_activities_to_story,
    assign_routes_to_story,
    create_story,
    create_story_profile,
    delete_story,
    get_story_with_author,
    list_stories_with_authors,
    reorder_stories,
    story_map_rows,
    story_member_aggregates,
    story_to_with_author,
    update_story,
)

from app.schemas.activity_media import RidePhoto
from app.services.media import get_media
from app.services.ride_photos import travel_photos

router = APIRouter()


@router.post("/stories", response_model=Story, status_code=201)
def create_story_endpoint(
    story: StoryCreate,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Create a new story for the signed-in rider (an old app's `profile_id` is ignored)."""
    profile_id = profile.id
    created_story = create_story(db=db, story=story)

    story_profile_create = StoryProfileCreate(
        story_id=created_story.id,
        profile_id=profile_id
    )
    create_story_profile(db=db, story_profile=story_profile_create)
    analytics.track(profile_id, "story_created", {"kind": created_story.kind})

    return created_story


@router.get("/stories", response_model=StoryListResponse)
def get_all_stories_endpoint(
    limit: int = Query(DEFAULT_STORY_LIMIT, ge=1, le=MAX_STORY_LIMIT),
    cursor: str | None = Query(None),
    kind: str = Query("travel"),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    """The signed-in rider's own stories: nobody sees another rider's."""
    try:
        return list_stories_with_authors(
            db,
            limit=limit,
            cursor=cursor,
            profile_id=profile.id,
            kind=kind,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@router.put("/stories/order", status_code=204)
def reorder_stories_endpoint(
    payload: StoryOrderUpdate,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    for story_id in payload.ids:
        require_owner(db, "story", story_id, profile)
    try:
        reorder_stories(db, payload.ids)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return None


@router.get("/stories/{story_id}", response_model=StoryWithAuthor)
def get_story_endpoint(
    story_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """One of the signed-in rider's own stories, with author information"""
    require_owner(db, "story", story_id, profile)
    story = get_story_with_author(db=db, story_id=story_id)
    if not story:
        raise HTTPException(status_code=404, detail="Story not found")
    last_at, first_at, distance_m = story_member_aggregates(db, story)
    return story_to_with_author(
        story,
        last_activity_at=last_at,
        first_activity_at=first_at,
        distance_m=distance_m,
    )


@router.get("/stories/{story_id}/map")
def get_story_map_endpoint(
    story_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    require_owner(db, "story", story_id, profile)
    story = get_story_with_author(db=db, story_id=story_id)
    if not story:
        raise HTTPException(status_code=404, detail="Story not found")
    if getattr(story, "kind", "travel") == "planned":
        return story_route_features(db, story_id)
    return feature_collection(story_map_rows(db, story_id))


@router.get("/stories/{story_id}/photos", response_model=list[RidePhoto])
def get_story_photos_endpoint(
    story_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    """The photos of the rider's rides in the travel, oldest first (the web's Ride Map)."""
    require_owner(db, "story", story_id, profile)
    return travel_photos(db, profile.id, story_id, get_media())


@router.get("/stories/{story_id}/stats", response_model=RidePeriodStats)
def get_story_stats_endpoint(
    story_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    require_owner(db, "story", story_id, profile)
    story = get_story_with_author(db=db, story_id=story_id)
    if not story:
        raise HTTPException(status_code=404, detail="Story not found")
    if getattr(story, "kind", "travel") == "planned":
        return get_planned_story_stats(db, story_id)
    return get_story_stats(db, story_id)


@router.get("/stories/{story_id}/activities", response_model=ActivityListResponse)
def get_story_activities_endpoint(
    story_id: UUID,
    limit: int = Query(DEFAULT_LIMIT, ge=1, le=MAX_LIMIT),
    cursor: str | None = Query(None),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    require_owner(db, "story", story_id, profile)
    story = get_story_with_author(db=db, story_id=story_id)
    if not story:
        raise HTTPException(status_code=404, detail="Story not found")
    if getattr(story, "kind", "travel") == "planned":
        return list_story_routes(db, story_id)
    try:
        return list_story_activities(db, story_id, limit=limit, cursor=cursor)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@router.post(
    "/stories/{story_id}/activities",
    response_model=StoryActivitiesAssignResult,
)
def assign_story_activities_endpoint(
    story_id: UUID,
    payload: StoryActivitiesAssign,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    try:
        assigned = assign_activities_to_story(
            db,
            story_id=story_id,
            profile_id=profile.id,
            payload=payload,
        )
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except PermissionError as exc:
        raise HTTPException(status_code=403, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return StoryActivitiesAssignResult(assigned=assigned)


@router.post(
    "/stories/{story_id}/routes",
    response_model=StoryActivitiesAssignResult,
)
def assign_story_routes_endpoint(
    story_id: UUID,
    payload: StoryRoutesAssign,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    try:
        assigned = assign_routes_to_story(
            db,
            story_id=story_id,
            profile_id=profile.id,
            payload=payload,
        )
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except PermissionError as exc:
        raise HTTPException(status_code=403, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return StoryActivitiesAssignResult(assigned=assigned)


@router.put("/stories/{story_id}", response_model=Story)
def update_story_endpoint(
    story_id: UUID,
    story_update: StoryUpdate,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Update a story (its owner only)"""
    require_owner(db, "story", story_id, profile)
    try:
        return update_story(db=db, story_id=story_id, story_update=story_update)
    except ValueError as e:
        raise HTTPException(status_code=404, detail=str(e)) from e


@router.delete("/stories/{story_id}", status_code=204)
def delete_story_endpoint(
    story_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Delete a story (its owner only)"""
    require_owner(db, "story", story_id, profile)
    if not delete_story(db=db, story_id=story_id):
        raise HTTPException(status_code=404, detail="Story not found")
    return None
