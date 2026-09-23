from __future__ import annotations

from datetime import datetime
from pathlib import Path
from uuid import UUID

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.dependencies import get_current_profile, get_db
from app.models.profile import Profile
from app.models.connected_account import ConnectedAccount
from app.schemas.activity import (
    ActivityFacetsResponse,
    ActivityListResponse,
    ActivityStatsResponse,
    IngestRequest,
    IngestResult,
    UploadResult,
)
from app.schemas.track_detail import TrackDetail
from app.services.activity_import import import_gpx, import_ingest_activity
from app.services.activity_merge import delete_provider_activities
from app.services.providers import ALL_IMPORT_PROVIDERS
from app.services.track_detail import activity_detail
from app.services.activity_list import (
    DEFAULT_LIMIT,
    MAX_LIMIT,
    ActivityListFilters,
    activity_facets,
    list_activities,
    map_activity_rows,
)
from app.services.activity_map import feature_collection
from app.services.activity_stats import get_activity_stats
from app.services.gpx_parse import extract_gpx_files_from_zip
from app.services.sync_queue import job_to_dict, latest_jobs_by_provider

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
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    return get_activity_stats(db, profile.id)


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
    imported = duplicates = failed = 0
    errors: list[str] = []
    for item in body.activities:
        try:
            result = import_ingest_activity(
                db,
                profile_id=profile.id,
                provider=provider,
                payload=item,
            )
            if result.status == "imported":
                imported += 1
            elif result.status == "enriched":
                imported += 1
            else:
                duplicates += 1
        except Exception as exc:
            failed += 1
            errors.append(f"{item.external_id}: {exc}")
    if provider == "apple_health":
        account = (
            db.query(ConnectedAccount)
            .filter(
                ConnectedAccount.profile_id == profile.id,
                ConnectedAccount.provider == "apple_health",
            )
            .first()
        )
        if account is not None:
            account.last_synced_at = datetime.utcnow()
            db.add(account)
            db.commit()
    return IngestResult(imported=imported, duplicates=duplicates, failed=failed, errors=errors[:8])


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
    return feature_collection(rows)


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
