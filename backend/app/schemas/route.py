from pydantic import BaseModel
from typing import Optional
from datetime import date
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
    startdate: Optional[date] = None
    image_url: Optional[str] = None


class RouteCreate(RouteBase):
    pass


class RouteUpdate(RouteBase):
    title: Optional[str] = None


class Route(RouteBase):
    id: UUID

    class Config:
        from_attributes = True

