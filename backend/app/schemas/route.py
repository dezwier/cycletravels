from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel


class RouteBase(BaseModel):
    title: str
    subtitle: Optional[str] = None
    summary: Optional[str] = None
    intro: Optional[str] = None
    text: Optional[str] = None
    country: Optional[str] = None
    length: Optional[float] = None
    elevation: Optional[float] = None
    difficulty: Optional[str] = None
    time_updated: Optional[datetime] = None
    image_url: Optional[str] = None
    gpx_url: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    category: Optional[str] = None


class RouteCreate(RouteBase):
    pass


class RouteUpdate(BaseModel):
    title: Optional[str] = None
    subtitle: Optional[str] = None
    summary: Optional[str] = None
    intro: Optional[str] = None
    text: Optional[str] = None
    country: Optional[str] = None
    length: Optional[float] = None
    elevation: Optional[float] = None
    difficulty: Optional[str] = None
    image_url: Optional[str] = None
    gpx_url: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    category: Optional[str] = None


class Route(RouteBase):
    id: UUID

    class Config:
        from_attributes = True


class AuthorInfo(BaseModel):
    id: UUID
    name: str  # This will display the user field from Profile
    avatar: Optional[str] = None  # lfd_account resolve_avatar: never null in a response

    class Config:
        from_attributes = True


class RouteWithAuthor(Route):
    author: Optional[AuthorInfo] = None

    class Config:
        from_attributes = True


class RouteSaveRequest(BaseModel):
    title: str
    coordinates: list[list[float]]
    elevations: Optional[list[float]] = None
    distance_m: float = 0
    duration_s: Optional[int] = None
    elevation_m: Optional[float] = None
    elevation_loss_m: Optional[float] = None
    waypoints: Optional[list[list[float]]] = None
    builder_prefs: Optional[dict] = None
    elevation_profile: Optional[list[dict]] = None
    surface_mix: Optional[list[dict]] = None


class RouteListItem(BaseModel):
    id: UUID
    name: Optional[str] = None
    provider: Optional[str] = None
    sport_type: Optional[str] = None
    started_at: Optional[str] = None
    distance_m: Optional[float] = None
    duration_s: Optional[int] = None
    elevation_m: Optional[float] = None
    min_lat: Optional[float] = None
    max_lat: Optional[float] = None
    min_lng: Optional[float] = None
    max_lng: Optional[float] = None
    preview: Optional[list[list[float]]] = None
    story_id: Optional[str] = None
    story_title: Optional[str] = None
    route_color: Optional[str] = None
    created_at: Optional[str] = None

