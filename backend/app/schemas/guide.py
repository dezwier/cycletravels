from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel


class GuideBase(BaseModel):
    title: str
    summary: Optional[str] = None
    text: Optional[str] = None
    image_url: Optional[str] = None


class GuideCreate(GuideBase):
    pass


class GuideUpdate(BaseModel):
    title: Optional[str] = None
    summary: Optional[str] = None
    text: Optional[str] = None
    image_url: Optional[str] = None


class Guide(GuideBase):
    id: UUID
    time_updated: datetime

    class Config:
        from_attributes = True


class AuthorInfo(BaseModel):
    id: UUID
    name: str  # This will display the user field from Profile
    avatar: Optional[str] = None  # lfd_account resolve_avatar: never null in a response

    class Config:
        from_attributes = True


class GuideWithAuthor(Guide):
    author: Optional[AuthorInfo] = None

    class Config:
        from_attributes = True

