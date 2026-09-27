from typing import Optional
from uuid import UUID

from pydantic import BaseModel, Field

from app.schemas.route_preview import ElevationSample, SurfaceShare


class HeartRateSample(BaseModel):
    d_m: float
    bpm: float
    t_s: Optional[float] = None


class PowerSample(BaseModel):
    d_m: float
    w: float
    t_s: Optional[float] = None


class SpeedSample(BaseModel):
    d_m: float
    kmh: float
    t_s: Optional[float] = None


class TrackDetail(BaseModel):
    id: UUID
    kind: str
    name: str
    distance_m: Optional[float] = None
    duration_s: Optional[int] = None
    elapsed_s: Optional[int] = None
    elevation_m: Optional[float] = None
    elevation_loss_m: Optional[float] = None
    coordinates: list[list[float]] = Field(default_factory=list)
    waypoints: list[list[float]] = Field(default_factory=list)
    elevation_profile: list[ElevationSample] = Field(default_factory=list)
    hr_profile: list[HeartRateSample] = Field(default_factory=list)
    power_profile: list[PowerSample] = Field(default_factory=list)
    speed_profile: list[SpeedSample] = Field(default_factory=list)
    surface_mix: list[SurfaceShare] = Field(default_factory=list)
    builder_prefs: Optional[dict] = None
    min_lat: Optional[float] = None
    max_lat: Optional[float] = None
    min_lng: Optional[float] = None
    max_lng: Optional[float] = None
