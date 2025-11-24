from pydantic import BaseModel
from typing import Optional
from datetime import datetime
from uuid import UUID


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


class TopicWithMessageCount(Topic):
    message_count: int

    class Config:
        from_attributes = True

