from pydantic import BaseModel
from typing import Optional
from datetime import date
from uuid import UUID


class ForumBase(BaseModel):
    title: str
    description: Optional[str] = None
    date_opened: date


class Forum(ForumBase):
    id: UUID

    class Config:
        from_attributes = True



