from pydantic import BaseModel
from uuid import UUID


class GuideProfileBase(BaseModel):
    guide_id: UUID
    profile_id: UUID


class GuideProfileCreate(GuideProfileBase):
    pass


class GuideProfile(GuideProfileBase):
    class Config:
        from_attributes = True

