from typing import Optional

from pydantic import BaseModel, Field, field_validator


MAX_WAYPOINTS = 20


class RoutePreviewRequest(BaseModel):
    points: list[list[float]]
    surface: Optional[float] = None
    directness: Optional[float] = None
    elevation: Optional[float] = None

    @field_validator("points")
    @classmethod
    def validate_points(cls, value: list[list[float]]) -> list[list[float]]:
        if len(value) < 2:
            raise ValueError("Need at least two points")
        if len(value) > MAX_WAYPOINTS:
            raise ValueError(f"At most {MAX_WAYPOINTS} waypoints")
        cleaned: list[list[float]] = []
        for point in value:
            if len(point) < 2:
                raise ValueError("Each point must be [longitude, latitude]")
            lng, lat = float(point[0]), float(point[1])
            if not -180.0 <= lng <= 180.0 or not -90.0 <= lat <= 90.0:
                raise ValueError("Point is out of range")
            cleaned.append([lng, lat])
        return cleaned

    @field_validator("surface", "directness", "elevation")
    @classmethod
    def clamp_preference(cls, value: Optional[float]) -> Optional[float]:
        if value is None:
            return None
        return max(0.0, min(1.0, float(value)))


class ElevationSample(BaseModel):
    d_m: float
    ele_m: float
    surface: Optional[str] = None


class SurfaceShare(BaseModel):
    surface: str
    distance_m: float = 0.0
    fraction: float = 0.0


class RoutePreviewResponse(BaseModel):
    coordinates: list[list[float]] = Field(default_factory=list)
    distance_m: float = 0.0
    elevation_m: float = 0.0
    elevation_loss_m: float = 0.0
    duration_s: int = 0
    elevations: Optional[list[float]] = None
    elevation_profile: list[ElevationSample] = Field(default_factory=list)
    surface_mix: list[SurfaceShare] = Field(default_factory=list)
