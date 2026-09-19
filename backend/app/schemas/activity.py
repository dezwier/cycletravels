from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel


class ConnectedAccountOut(BaseModel):
    provider: str
    connected: bool
    configured: bool
    display_name: Optional[str] = None
    last_synced_at: Optional[datetime] = None
    ride_count: int = 0

    class Config:
        from_attributes = True


class SyncJobOut(BaseModel):
    id: UUID
    provider: str
    status: str
    cancel_requested: bool = False
    discovered_count: int = 0
    imported_count: int = 0
    skipped_duplicate_count: int = 0
    skipped_non_cycling_count: int = 0
    failed_count: int = 0
    remaining_count: Optional[int] = None
    phase: Optional[str] = None
    rate_limited_until: Optional[datetime] = None
    rate_limit_kind: Optional[str] = None
    error_message: Optional[str] = None
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None
    finished_at: Optional[datetime] = None


class IntegrationStatus(BaseModel):
    account: ConnectedAccountOut
    job: Optional[SyncJobOut] = None


class IntegrationsResponse(BaseModel):
    integrations: list[IntegrationStatus]


class AuthorizeResponse(BaseModel):
    url: str
    configured: bool


class UploadResult(BaseModel):
    imported: int
    duplicates: int
    failed: int
    errors: list[str] = []
