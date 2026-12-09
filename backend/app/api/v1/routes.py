from pathlib import Path
from typing import List
from uuid import UUID

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from lfd_account import resolve_avatar
from sqlalchemy.orm import Session

from app.core.analytics import analytics
from app.core.config import settings
from app.core.dependencies import get_current_profile, get_db
from app.core.ownership import require_owner
from app.models.profile import Profile
from app.schemas.activity import UploadResult
from app.schemas.route import (
    AuthorInfo,
    Route,
    RouteCreate,
    RouteListItem,
    RouteSaveRequest,
    RouteUpdate,
    RouteWithAuthor,
)
from app.schemas.route_profile import RouteProfileCreate
from app.schemas.track_detail import TrackDetail
from app.services.gpx_parse import extract_gpx_files_from_zip
from app.services.route import (
    create_route,
    create_route_profile,
    delete_route,
    get_route_with_author,
    update_route,
)
from app.services.route_gpx import (
    import_uploaded_route,
    list_profile_gpx_routes,
    route_to_list_item,
    save_planned_route,
    update_planned_route,
)
from app.services.track_detail import route_detail

router = APIRouter()


@router.post("/routes/save", response_model=RouteListItem, status_code=201)
def save_planned_route_endpoint(
    body: RouteSaveRequest,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    try:
        route = save_planned_route(
            db,
            profile,
            title=body.title,
            coordinates=body.coordinates,
            elevations=body.elevations,
            distance_m=body.distance_m,
            duration_s=body.duration_s,
            elevation_m=body.elevation_m,
            elevation_loss_m=body.elevation_loss_m,
            waypoints=body.waypoints,
            builder_prefs=body.builder_prefs,
            elevation_profile=body.elevation_profile,
            surface_mix=body.surface_mix,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    analytics.track(profile.id, "route_planned")
    return RouteListItem(**route_to_list_item(route))


@router.post("/routes/upload", response_model=UploadResult)
async def upload_route_gpx(
    file: UploadFile = File(...),
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    filename = (file.filename or "upload.gpx").lower()
    content = await file.read()
    max_bytes = settings.MAX_GPX_UPLOAD_MB * 1024 * 1024
    if len(content) > max_bytes:
        raise HTTPException(
            status_code=400,
            detail=f"File too large. Maximum {settings.MAX_GPX_UPLOAD_MB}MB",
        )
    if filename.endswith(".zip"):
        try:
            files = extract_gpx_files_from_zip(content)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
    elif filename.endswith(".gpx"):
        files = [(file.filename or "upload.gpx", content)]
    else:
        raise HTTPException(
            status_code=400,
            detail="Upload a .gpx file or a .zip of GPX files",
        )

    imported = failed = 0
    errors: list[str] = []
    for name, data in files:
        try:
            import_uploaded_route(db, profile, gpx_bytes=data, filename=name)
            imported += 1
        except Exception as exc:
            failed += 1
            errors.append(f"{Path(name).name}: {exc}")
    if imported:
        analytics.track(profile.id, "route_uploaded", {"routes": imported})
    return UploadResult(imported=imported, duplicates=0, failed=failed, errors=errors[:8])


@router.post("/routes", response_model=Route, status_code=201)
def create_route_endpoint(
    route: RouteCreate,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    profile_id = profile.id  # the signed-in rider; an old app's `profile_id` is ignored
    """Create a new route and associate it with a profile"""
    created_route = create_route(db=db, route=route)
    route_profile_create = RouteProfileCreate(
        route_id=created_route.id,
        profile_id=profile_id
    )
    create_route_profile(db=db, route_profile=route_profile_create)
    return created_route


@router.get("/routes", response_model=List[RouteListItem])
def get_all_routes_endpoint(
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    """Current user's GPX-backed routes."""
    routes = list_profile_gpx_routes(db, profile.id)
    return [RouteListItem(**route_to_list_item(route)) for route in routes]


@router.get("/routes/{route_id}/detail", response_model=TrackDetail)
def get_route_detail_endpoint(
    route_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    detail = route_detail(db, profile, route_id)
    if detail is None:
        raise HTTPException(status_code=404, detail="Route not found")
    return TrackDetail(**detail)


@router.put("/routes/{route_id}/track", response_model=RouteListItem)
def update_planned_route_endpoint(
    route_id: UUID,
    body: RouteSaveRequest,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    try:
        route = update_planned_route(
            db,
            profile,
            route_id,
            title=body.title,
            coordinates=body.coordinates,
            elevations=body.elevations,
            distance_m=body.distance_m,
            duration_s=body.duration_s,
            elevation_m=body.elevation_m,
            elevation_loss_m=body.elevation_loss_m,
            waypoints=body.waypoints,
            builder_prefs=body.builder_prefs,
            elevation_profile=body.elevation_profile,
            surface_mix=body.surface_mix,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    if route is None:
        raise HTTPException(status_code=404, detail="Route not found")
    return RouteListItem(**route_to_list_item(route))


@router.get("/routes/{route_id}", response_model=RouteWithAuthor)
def get_route_endpoint(
    route_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """One of the signed-in rider's own routes, with author information"""
    require_owner(db, "route", route_id, profile)
    route = get_route_with_author(db=db, route_id=route_id)
    if not route:
        raise HTTPException(status_code=404, detail="Route not found")

    author = None
    if route.profiles and len(route.profiles) > 0:
        profile = route.profiles[0].profile
        author = AuthorInfo(
            id=profile.id,
            name=profile.user,
            avatar=resolve_avatar(profile.avatar, profile.id),
        )

    return RouteWithAuthor(
        id=route.id,
        title=route.title,
        subtitle=route.subtitle,
        summary=route.summary,
        intro=route.intro,
        text=route.text,
        country=route.country,
        length=route.length,
        elevation=route.elevation,
        difficulty=route.difficulty,
        time_updated=route.time_updated,
        image_url=route.image_url,
        gpx_url=route.gpx_url,
        latitude=route.latitude,
        longitude=route.longitude,
        category=route.category,
        author=author
    )


@router.put("/routes/{route_id}", response_model=Route)
def update_route_endpoint(
    route_id: UUID,
    route_update: RouteUpdate,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Update a route by ID"""
    require_owner(db, "route", route_id, profile)
    updated_route = update_route(db=db, route_id=route_id, route_update=route_update)
    if not updated_route:
        raise HTTPException(status_code=404, detail="Route not found")
    return updated_route


@router.delete("/routes/{route_id}", status_code=204)
def delete_route_endpoint(
    route_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Delete a route by ID"""
    require_owner(db, "route", route_id, profile)
    deleted = delete_route(db=db, route_id=route_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Route not found")
    return None
