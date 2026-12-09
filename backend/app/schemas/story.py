import re
from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel, Field, field_validator

_ROUTE_COLOR = re.compile(r"^#[0-9A-Fa-f]{6}$")


def normalize_route_color(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    if not _ROUTE_COLOR.fullmatch(text):
        raise ValueError("route_color must be #RRGGBB")
    return text.upper()


class StoryBase(BaseModel):
    title: str
    summary: Optional[str] = None
    text: Optional[str] = None
    latitude: float
    longitude: float
    route_id: Optional[UUID] = None
    image_url: Optional[str] = None
    route_color: Optional[str] = None
    kind: str = "travel"

    @field_validator("kind")
    @classmethod
    def _kind(cls, value: str) -> str:
        if value not in ("travel", "planned"):
            raise ValueError("kind must be travel or planned")
        return value

    @field_validator("route_color")
    @classmethod
    def _route_color(cls, value: Optional[str]) -> Optional[str]:
        return normalize_route_color(value)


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
    route_color: Optional[str] = None

    @field_validator("route_color")
    @classmethod
    def _route_color(cls, value: Optional[str]) -> Optional[str]:
        return normalize_route_color(value)


class Story(StoryBase):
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


class StoryWithAuthor(Story):
    author: Optional[AuthorInfo] = None
    sort_order: Optional[int] = None
    last_activity_at: Optional[datetime] = None
    first_activity_at: Optional[datetime] = None
    distance_m: Optional[float] = None
    preview: list[list[list[float]]] = Field(default_factory=list)

    class Config:
        from_attributes = True


class StoryListResponse(BaseModel):
    items: list[StoryWithAuthor]
    next_cursor: Optional[str] = None
    total: int = 0


class StoryOrderUpdate(BaseModel):
    ids: list[UUID]


class ActivityAssignFilters(BaseModel):
    name: Optional[str] = None
    started_after: Optional[datetime] = None
    started_before: Optional[datetime] = None
    min_distance_m: Optional[float] = None
    max_distance_m: Optional[float] = None
    min_duration_s: Optional[int] = None
    max_duration_s: Optional[int] = None
    sport_type: list[str] = []
    story_id: list[UUID] = []


class StoryActivitiesAssign(BaseModel):
    activity_ids: list[UUID] = []
    select_all: bool = False
    exclude_ids: list[UUID] = []
    filters: Optional[ActivityAssignFilters] = None


class StoryActivitiesAssignResult(BaseModel):
    assigned: int


class StoryRoutesAssign(BaseModel):
    route_ids: list[UUID] = []
    select_all: bool = False
    exclude_ids: list[UUID] = []
