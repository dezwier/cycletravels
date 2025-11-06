from pydantic import BaseModel
from typing import Optional
from datetime import datetime
from uuid import UUID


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
    image_url: Optional[str] = None

    class Config:
        from_attributes = True


class RouteWithAuthor(Route):
    author: Optional[AuthorInfo] = None

    class Config:
        from_attributes = True

