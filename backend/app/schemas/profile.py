from pydantic import BaseModel, EmailStr
from typing import Optional
from datetime import date, datetime
from uuid import UUID


class ProfileBase(BaseModel):
    name: str
    bio: Optional[str] = None
    image_url: Optional[str] = None
    joined_since: date
    trips_done: int = 0
    km_ridden: float = 0.0
    elevation_done: float = 0.0
    countries_done: int = 0


class ProfileCreate(BaseModel):
    """Minimal profile creation with just email and password"""
    email: EmailStr
    password: str


class ProfileLogin(BaseModel):
    """Login credentials"""
    email: EmailStr
    password: str


class ProfileUpdate(BaseModel):
    name: Optional[str] = None
    email: Optional[EmailStr] = None
    password: Optional[str] = None
    bio: Optional[str] = None
    image_url: Optional[str] = None
    joined_since: Optional[date] = None
    trips_done: Optional[int] = None
    km_ridden: Optional[float] = None
    elevation_done: Optional[float] = None
    countries_done: Optional[int] = None


class Profile(ProfileBase):
    id: UUID
    email: EmailStr

    class Config:
        from_attributes = True
