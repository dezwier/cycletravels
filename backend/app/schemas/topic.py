from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel


class TopicBase(BaseModel):
    title: str
    description: Optional[str] = None
    forum_id: UUID


class TopicCreate(TopicBase):
    pass


class TopicCreateWithMessage(BaseModel):
    title: str
    description: Optional[str] = None
    forum_id: UUID
    first_message: str


class Topic(TopicBase):
    id: UUID
    timestamp_opened: datetime

    class Config:
        from_attributes = True

