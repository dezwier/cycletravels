from uuid import UUID

from pydantic import BaseModel


class GuideProfileBase(BaseModel):
    guide_id: UUID
    profile_id: UUID


class GuideProfileCreate(GuideProfileBase):
    pass


class GuideProfile(GuideProfileBase):
    class Config:
        from_attributes = True

