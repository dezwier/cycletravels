from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel


class MessageBase(BaseModel):
    message: str
    topic_id: UUID
    profile_id: UUID


class MessageCreate(MessageBase):
    pass


class MessageCreateRequest(BaseModel):
    """Request body for creating a message (topic_id and profile_id come from URL/query params)"""
    message: str


class MessageUpdate(BaseModel):
    """Schema for updating a message"""
    message: str


class MessageUpdateRequest(BaseModel):
    """Request body for updating a message (profile_id comes from query params)"""
    message: str


class Message(MessageBase):
    id: UUID
    timestamp: datetime

    class Config:
        from_attributes = True

