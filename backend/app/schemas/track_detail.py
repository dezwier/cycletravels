from typing import Optional
from uuid import UUID

from pydantic import BaseModel, Field

from app.schemas.route_preview import ElevationSample, SurfaceShare


class TrackDetail(BaseModel):
    id: UUID
    kind: str
    name: str
    distance_m: Optional[float] = None
    duration_s: Optional[int] = None
    elevation_m: Optional[float] = None
    elevation_loss_m: Optional[float] = None
    coordinates: list[list[float]] = Field(default_factory=list)
    waypoints: list[list[float]] = Field(default_factory=list)
    elevation_profile: list[ElevationSample] = Field(default_factory=list)
    surface_mix: list[SurfaceShare] = Field(default_factory=list)
    builder_prefs: Optional[dict] = None
    min_lat: Optional[float] = None
    max_lat: Optional[float] = None
    min_lng: Optional[float] = None
    max_lng: Optional[float] = None
