"""The web app's example map for visitors who are not signed in: read-only, no token.

The same shapes as /activities/map, /stories, /activities/{id}/detail and the photos, for the
rider in EXAMPLE_PROFILE_ID, limited to their travels (app/services/example_map.py). 404 when unset.
"""
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app.core.dependencies import get_db
from app.schemas.activity import ActivityListResponse, RidePeriodStats
from app.schemas.activity_media import RidePhoto
from app.schemas.story import StoryListResponse, StoryWithAuthor
from app.schemas.track_detail import TrackDetail
from app.services.activity_list import DEFAULT_LIMIT, MAX_LIMIT
from app.services.example_map import (
    example_map,
    example_profile_id,
    example_ride_detail,
    example_ride_photos,
    example_travel,
    example_travel_out,
    example_travel_photos,
    example_travel_rides,
    example_travel_stats,
    example_travels,
)
from app.services.media import get_media

router = APIRouter(prefix="/example", tags=["example"])


def _example_rider() -> UUID:
    profile_id = example_profile_id()
    if profile_id is None:
        raise HTTPException(status_code=404, detail="No example map")
    return profile_id


def _travel(db: Session, profile_id: UUID, story_id: UUID):
    story = example_travel(db, profile_id, story_id)
    if story is None:
        raise HTTPException(status_code=404, detail="Story not found")
    return story


@router.get("/activities/map")
def get_example_map(
    profile_id: UUID = Depends(_example_rider),
    db: Session = Depends(get_db),
):
    return example_map(db, profile_id)


@router.get("/activities/{activity_id}/detail", response_model=TrackDetail)
def get_example_ride(
    activity_id: UUID,
    profile_id: UUID = Depends(_example_rider),
    db: Session = Depends(get_db),
):
    detail = example_ride_detail(db, profile_id, activity_id)
    if detail is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    return TrackDetail(**detail)


@router.get("/activities/{activity_id}/photos", response_model=list[RidePhoto])
def get_example_ride_photos(
    activity_id: UUID,
    profile_id: UUID = Depends(_example_rider),
    db: Session = Depends(get_db),
):
    photos = example_ride_photos(db, profile_id, activity_id, get_media())
    if photos is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    return photos


@router.get("/stories/{story_id}/photos", response_model=list[RidePhoto])
def get_example_travel_photos(
    story_id: UUID,
    profile_id: UUID = Depends(_example_rider),
    db: Session = Depends(get_db),
):
    _travel(db, profile_id, story_id)
    return example_travel_photos(db, profile_id, story_id, get_media())


@router.get("/stories", response_model=StoryListResponse)
def get_example_travels(
    profile_id: UUID = Depends(_example_rider),
    db: Session = Depends(get_db),
):
    return example_travels(db, profile_id)


@router.get("/stories/{story_id}", response_model=StoryWithAuthor)
def get_example_travel(
    story_id: UUID,
    profile_id: UUID = Depends(_example_rider),
    db: Session = Depends(get_db),
):
    return example_travel_out(db, _travel(db, profile_id, story_id))


@router.get("/stories/{story_id}/stats", response_model=RidePeriodStats)
def get_example_travel_stats(
    story_id: UUID,
    profile_id: UUID = Depends(_example_rider),
    db: Session = Depends(get_db),
):
    _travel(db, profile_id, story_id)
    return example_travel_stats(db, story_id)


@router.get("/stories/{story_id}/activities", response_model=ActivityListResponse)
def get_example_travel_rides(
    story_id: UUID,
    limit: int = Query(DEFAULT_LIMIT, ge=1, le=MAX_LIMIT),
    cursor: str | None = Query(None),
    profile_id: UUID = Depends(_example_rider),
    db: Session = Depends(get_db),
):
    _travel(db, profile_id, story_id)
    try:
        return example_travel_rides(db, story_id, limit=limit, cursor=cursor)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
