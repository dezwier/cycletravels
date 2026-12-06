from uuid import UUID

from pydantic import BaseModel


class RouteProfileBase(BaseModel):
    route_id: UUID
    profile_id: UUID


class RouteProfileCreate(RouteProfileBase):
    pass


class RouteProfile(RouteProfileBase):
    class Config:
        from_attributes = True

