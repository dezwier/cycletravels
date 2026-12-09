from datetime import date, datetime
from typing import Optional
from uuid import UUID

from lfd_account import check_avatar, resolve_avatar
from pydantic import BaseModel, EmailStr, field_validator, model_validator


class ProfileBase(BaseModel):
    user: str
    full_name: Optional[str] = None
    bio: Optional[str] = None
    # One of the shared avatars (learnfromdata shared/account/SPEC.md, Avatars).
    avatar: Optional[str] = None
    joined_since: date
    trips_done: int = 0
    km_ridden: float = 0.0
    elevation_done: float = 0.0
    countries_done: int = 0
    days_ridden: int = 0
    tiles_done: int = 0
    location: Optional[str] = None


class ProfileUpdate(BaseModel):
    user: Optional[str] = None
    full_name: Optional[str] = None
    bio: Optional[str] = None
    avatar: Optional[str] = None
    joined_since: Optional[date] = None
    trips_done: Optional[int] = None
    km_ridden: Optional[float] = None
    elevation_done: Optional[float] = None
    countries_done: Optional[int] = None
    days_ridden: Optional[int] = None
    tiles_done: Optional[int] = None
    location: Optional[str] = None

    @field_validator("avatar")
    @classmethod
    def _known_avatar(cls, value: Optional[str]) -> Optional[str]:
        return None if value is None else check_avatar(value)


class Profile(ProfileBase):
    id: UUID
    email: EmailStr

    @model_validator(mode="after")
    def _resolved_avatar(self) -> "Profile":
        """The stored avatar, else the rider's fixed fallback: never null."""
        self.avatar = resolve_avatar(self.avatar, self.id)
        return self

    class Config:
        from_attributes = True


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    profile: Profile
