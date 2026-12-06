from uuid import UUID

from pydantic import BaseModel


class StoryProfileCreate(BaseModel):
    story_id: UUID
    profile_id: UUID

    class Config:
        from_attributes = True

