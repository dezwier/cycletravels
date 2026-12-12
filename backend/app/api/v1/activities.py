from __future__ import annotations

from datetime import datetime
from pathlib import Path
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile
from sqlalchemy.orm import Session

from app.core.analytics import analytics
from app.core.config import settings
from app.core.dependencies import get_current_profile, get_db
from app.models.profile import Profile
from app.schemas.activity import (
    ActivityFacetsResponse,
    ActivityListResponse,
    ActivityStatsResponse,
    IngestRequest,
    IngestResult,
    UploadResult,
)
from app.schemas.activity_media import (
    ActivityMediaOrderUpdate,
    ActivityMediaOut,
    RidePhoto,
)
from app.schemas.track_detail import TrackDetail
from app.services.activity_import import import_gpx
from app.services.activity_list import (
    DEFAULT_LIMIT,
    MAX_LIMIT,
    ActivityListFilters,
    activity_facets,
    cover_media_by_activity,
    list_activities,
    map_activity_rows,
)
from app.services.activity_map import feature_collection
from app.services.activity_media import (
    MediaRejected,
    add_activity_media,
    delete_activity_media,
    list_activity_media,
    parse_captured_at,
    reorder_activity_media,
    resolve_media_file,
)
from app.services.activity_merge import delete_provider_activities
from app.services.activity_stats import get_activity_stats
from app.services.gpx_parse import extract_gpx_files_from_zip
from app.services.ingest_queue import IngestTooLarge, enqueue_ingest_batches
from app.services.job_queue import enqueue_media_compression
from app.services.media import get_media, media_response
from app.services.providers import ALL_IMPORT_PROVIDERS
from app.services.ride_photos import ride_photos
from app.services.sync_queue import job_to_dict, latest_jobs_by_provider
from app.services.track_detail import activity_detail

router = APIRouter()

UPLOAD_PROVIDERS = {"upload", "komoot", "strava", "apple_health"}


def activity_list_filters(
    name: str | None = Query(None),
    started_after: datetime | None = Query(None),
    started_before: datetime | None = Query(None),
    min_distance_m: float | None = Query(None),
    max_distance_m: float | None = Query(None),
    min_duration_s: int | None = Query(None),
    max_duration_s: int | None = Query(None),
    sport_type: list[str] | None = Query(None),
    story_id: list[UUID] | None = Query(None),
) -> ActivityListFilters:
    return ActivityListFilters(
        name=name,
        started_after=started_after,
        started_before=started_before,
        min_distance_m=min_distance_m,
        max_distance_m=max_distance_m,
        min_duration_s=min_duration_s,
        max_duration_s=max_duration_s,
        sport_types=tuple(sport_type or ()),
        story_ids=tuple(story_id or ()),
    )


@router.get("/activities/facets", response_model=ActivityFacetsResponse)
def activity_facet_values(
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    return activity_facets(db, profile.id)


@router.get("/activities", response_model=ActivityListResponse)
def activity_list(
    limit: int = Query(DEFAULT_LIMIT, ge=1, le=MAX_LIMIT),
    cursor: str | None = Query(None),
    filters: ActivityListFilters = Depends(activity_list_filters),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    try:
        return list_activities(
            db,
            profile.id,
            filters,
            limit=limit,
            cursor=cursor,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@router.get("/activities/stats", response_model=ActivityStatsResponse)
def activity_stats(
    charts: bool = Query(False),
    exploration: bool = Query(False),
    highlights: bool = Query(False),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    return get_activity_stats(
        db,
        profile.id,
        include_charts=charts,
        include_exploration=exploration,
        include_highlights=highlights,
    )


@router.get("/activities/sync")
def sync_status(
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    jobs = latest_jobs_by_provider(db, profile.id)
    return {"jobs": [job_to_dict(job) for job in jobs.values()]}


@router.post("/activities/upload", response_model=UploadResult)
async def upload_activities(
    file: UploadFile = File(...),
    provider: str = Query("upload"),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    if provider not in UPLOAD_PROVIDERS:
        raise HTTPException(status_code=400, detail="Invalid provider")
    filename = (file.filename or "upload.gpx").lower()
    content = await file.read()
    max_bytes = settings.MAX_GPX_UPLOAD_MB * 1024 * 1024
    if len(content) > max_bytes:
        raise HTTPException(status_code=400, detail=f"File too large. Maximum {settings.MAX_GPX_UPLOAD_MB}MB")

    files: list[tuple[str, bytes]]
    if filename.endswith(".zip"):
        try:
            files = extract_gpx_files_from_zip(content)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
    elif filename.endswith(".gpx"):
        files = [(file.filename or "upload.gpx", content)]
    else:
        raise HTTPException(status_code=400, detail="Upload a .gpx file or a .zip of GPX files")

    imported = duplicates = failed = 0
    errors: list[str] = []
    for name, data in files:
        external_id = f"upload:{Path(name).stem}:{len(data)}"
        try:
            result = import_gpx(
                db,
                profile_id=profile.id,
                provider=provider,
                external_id=external_id,
                gpx_bytes=data,
                name=Path(name).stem,
            )
            if result.status == "imported":
                imported += 1
            else:
                duplicates += 1
        except Exception as exc:
            failed += 1
            errors.append(f"{name}: {exc}")
    if imported:
        analytics.track(profile.id, "rides_uploaded", {"provider": provider, "rides": imported})
    return UploadResult(imported=imported, duplicates=duplicates, failed=failed, errors=errors[:8])


@router.post("/activities/ingest", response_model=IngestResult)
def ingest_activities(
    body: IngestRequest,
    provider: str = Query("apple_health"),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    if provider not in ALL_IMPORT_PROVIDERS:
        raise HTTPException(status_code=400, detail="Invalid provider")
    try:
        accepted = enqueue_ingest_batches(db, profile.id, provider, body.activities)
    except IngestTooLarge as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return IngestResult(imported=0, duplicates=0, failed=0, errors=[], accepted=accepted)


@router.delete("/activities")
def delete_activities(
    provider: str = Query(...),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    if provider not in UPLOAD_PROVIDERS:
        raise HTTPException(status_code=400, detail="Invalid provider")
    deleted = delete_provider_activities(db, profile.id, provider)
    return {"deleted": deleted, "provider": provider}


@router.get("/activities/map")
def map_activities(
    after: datetime | None = Query(None),
    filters: ActivityListFilters = Depends(activity_list_filters),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    rows = map_activity_rows(db, profile.id, filters, after=after)
    covers = cover_media_by_activity(db, [row.id for row in rows])
    return feature_collection(rows, covers)


@router.get("/activities/{activity_id}/detail", response_model=TrackDetail)
def get_activity_detail_endpoint(
    activity_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    detail = activity_detail(db, profile, activity_id)
    if detail is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    return TrackDetail(**detail)


def _media_limits() -> tuple[int, int]:
    return (
        settings.MAX_IMAGE_SIZE_MB * 1024 * 1024,
        settings.MAX_VIDEO_SIZE_MB * 1024 * 1024,
    )


def _reject(exc: MediaRejected) -> HTTPException:
    return HTTPException(status_code=exc.status_code, detail=exc.detail)


@router.get("/activities/{activity_id}/media", response_model=list[ActivityMediaOut])
def get_activity_media(
    activity_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    rows = list_activity_media(db, profile, activity_id)
    if rows is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    return rows


@router.get("/activities/{activity_id}/photos", response_model=list[RidePhoto])
def get_ride_photos(
    activity_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    """The ride's photos and videos with links a browser can open (the web's Ride Map)."""
    photos = ride_photos(db, profile.id, activity_id, get_media())
    if photos is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    return photos


@router.post("/activities/{activity_id}/media", response_model=ActivityMediaOut)
def post_activity_media(
    activity_id: UUID,
    file: UploadFile = File(...),
    captured_at: str = Form(...),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
    source_asset_id: str = Form(""),
):
    try:
        when = parse_captured_at(captured_at)
    except ValueError:
        raise HTTPException(status_code=400, detail="Invalid captured_at") from None
    image_limit, video_limit = _media_limits()
    try:
        created = add_activity_media(
            db,
            profile,
            activity_id,
            file,
            when,
            source_asset_id=source_asset_id,
            store=get_media(),
            max_image_bytes=image_limit,
            max_video_bytes=video_limit,
        )
    except MediaRejected as exc:
        raise _reject(exc) from exc
    if created is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    if created.kind == "video":
        enqueue_media_compression(created.id)
    return created


@router.put("/activities/{activity_id}/media/order", status_code=204)
def reorder_activity_media_route(
    activity_id: UUID,
    payload: ActivityMediaOrderUpdate,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    updated = reorder_activity_media(db, profile, activity_id, payload.ids)
    if updated is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    return None


@router.delete("/activities/{activity_id}/media/{media_id}", status_code=204)
def delete_activity_media_route(
    activity_id: UUID,
    media_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    removed = delete_activity_media(
        db,
        profile,
        activity_id,
        media_id,
        get_media(),
    )
    if removed is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    if not removed:
        raise HTTPException(status_code=404, detail="Media not found")
    return None


@router.get("/activities/media/files/{filename}")
def get_activity_media_file(
    filename: str,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    try:
        found = resolve_media_file(db, profile, filename)
    except MediaRejected as exc:
        raise _reject(exc) from exc
    if found is None:
        raise HTTPException(status_code=404, detail="Media not found")
    key, media_type = found
    return media_response(key, media_type, private=True)
