from pydantic import BaseModel
from uuid import UUID


class StoryProfileCreate(BaseModel):
    story_id: UUID
    profile_id: UUID

    class Config:
        from_attributes = True

