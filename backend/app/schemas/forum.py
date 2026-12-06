from datetime import date
from typing import Optional
from uuid import UUID

from pydantic import BaseModel


class ForumBase(BaseModel):
    title: str
    description: Optional[str] = None
    date_opened: date


class Forum(ForumBase):
    id: UUID

    class Config:
        from_attributes = True



