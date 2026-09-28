from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel


class ActivityMediaOut(BaseModel):
    id: UUID
    kind: str
    url: str
    captured_at: Optional[datetime] = None
    source_asset_id: Optional[str] = None
    sort_order: int = 0


class ActivityMediaOrderUpdate(BaseModel):
    ids: list[UUID]
