from pydantic import BaseModel
from typing import Optional
from datetime import datetime
from uuid import UUID


class StoryBase(BaseModel):
    title: str
    summary: Optional[str] = None
    text: Optional[str] = None
    latitude: float
    longitude: float
    route_id: Optional[UUID] = None
    image_url: Optional[str] = None


class StoryCreate(StoryBase):
    pass


class StoryUpdate(BaseModel):
    title: Optional[str] = None
    summary: Optional[str] = None
    text: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    route_id: Optional[UUID] = None
    image_url: Optional[str] = None


class Story(StoryBase):
    id: UUID
    time_updated: datetime

    class Config:
        from_attributes = True


class AuthorInfo(BaseModel):
    id: UUID
    name: str  # This will display the user field from Profile
    image_url: Optional[str] = None

    class Config:
        from_attributes = True


class StoryWithAuthor(Story):
    author: Optional[AuthorInfo] = None

    class Config:
        from_attributes = True

