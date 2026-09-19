from __future__ import annotations

from datetime import datetime
from pathlib import Path

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.dependencies import get_current_profile, get_db
from app.models.profile import Profile
from app.models.user_activity import UserActivity
from app.schemas.activity import ActivityStatsResponse, UploadResult
from app.services.activity_import import import_gpx
from app.services.activity_map import feature_collection, naive_utc
from app.services.activity_stats import get_activity_stats
from app.services.gpx_parse import extract_gpx_files_from_zip
from app.services.gpx_storage import get_gpx_storage
from app.services.sync_queue import job_to_dict, latest_jobs_by_provider

router = APIRouter()

UPLOAD_PROVIDERS = {"upload", "komoot", "strava"}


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


@router.delete("/activities")
def delete_activities(
    provider: str = Query(...),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    if provider not in UPLOAD_PROVIDERS:
        raise HTTPException(status_code=400, detail="Invalid provider")
    q = db.query(UserActivity).filter(
        UserActivity.profile_id == profile.id,
        UserActivity.provider == provider,
    )
    rows = q.all()
    storage = get_gpx_storage()
    deleted = 0
    for row in rows:
        if row.gpx_storage_key:
            storage.delete(row.gpx_storage_key)
        db.delete(row)
        deleted += 1
    db.commit()
    return {"deleted": deleted, "provider": provider}


@router.get("/activities/map")
def map_activities(
    after: datetime | None = Query(None),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    q = db.query(UserActivity).filter(
        UserActivity.profile_id == profile.id,
        UserActivity.duplicate_of_id.is_(None),
        UserActivity.geometry_simplified.isnot(None),
    )
    if after is not None:
        q = q.filter(UserActivity.created_at > naive_utc(after))
    rows = q.order_by(UserActivity.created_at.asc()).all()
    return feature_collection(rows)
