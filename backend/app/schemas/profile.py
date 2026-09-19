from pydantic import BaseModel, EmailStr
from typing import Optional
from datetime import date, datetime
from uuid import UUID


class ProfileBase(BaseModel):
    user: str
    full_name: Optional[str] = None
    bio: Optional[str] = None
    image_url: Optional[str] = None
    joined_since: date
    trips_done: int = 0
    km_ridden: float = 0.0
    elevation_done: float = 0.0
    countries_done: int = 0
    days_ridden: int = 0
    tiles_done: int = 0
    location: Optional[str] = None


class ProfileCreate(BaseModel):
    """Minimal profile creation with just email and password"""
    email: EmailStr
    password: str


class ProfileLogin(BaseModel):
    """Login credentials"""
    email: EmailStr
    password: str


class ProfileUpdate(BaseModel):
    user: Optional[str] = None
    full_name: Optional[str] = None
    email: Optional[EmailStr] = None
    password: Optional[str] = None
    bio: Optional[str] = None
    image_url: Optional[str] = None
    joined_since: Optional[date] = None
    trips_done: Optional[int] = None
    km_ridden: Optional[float] = None
    elevation_done: Optional[float] = None
    countries_done: Optional[int] = None
    days_ridden: Optional[int] = None
    tiles_done: Optional[int] = None
    location: Optional[str] = None


class Profile(ProfileBase):
    id: UUID
    email: EmailStr

    class Config:
        from_attributes = True


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    profile: Profile
