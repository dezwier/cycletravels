from fastapi import APIRouter, HTTPException

from app.schemas.route_preview import RoutePreviewRequest, RoutePreviewResponse
from app.services.route_builder import (
    RouteBuilderConfigError,
    RouteBuilderUpstreamError,
    preview_route,
)

router = APIRouter()


@router.post("/routes/preview", response_model=RoutePreviewResponse)
def preview_route_endpoint(body: RoutePreviewRequest) -> RoutePreviewResponse:
    try:
        preview = preview_route(
            body.points,
            surface=body.surface,
            directness=body.directness,
            elevation=body.elevation,
        )
    except RouteBuilderConfigError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except RouteBuilderUpstreamError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc
    return RoutePreviewResponse(
        coordinates=preview.coordinates,
        distance_m=preview.distance_m,
        elevation_m=preview.elevation_m,
        elevation_loss_m=preview.elevation_loss_m,
        duration_s=preview.duration_s,
        elevations=preview.elevations,
        elevation_profile=preview.elevation_profile,
        surface_mix=preview.surface_mix,
    )
