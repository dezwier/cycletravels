from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime
from typing import Optional, Protocol


class ProviderNotConfigured(Exception):
    pass


class ProviderAuthError(Exception):
    pass


class RateLimitError(Exception):
    def __init__(
        self,
        retry_at: datetime,
        message: str = "Rate limited",
        kind: str = "short",
    ):
        super().__init__(message)
        self.retry_at = retry_at
        self.kind = kind  # "short" (15-minute window) or "daily"



@dataclass
class OAuthTokens:
    access_token: str
    refresh_token: Optional[str] = None
    expires_at: Optional[datetime] = None
    scopes: Optional[str] = None
    external_user_id: Optional[str] = None
    display_name: Optional[str] = None


@dataclass
class ListedActivity:
    external_id: str
    name: str
    sport_type: str
    started_at: Optional[datetime]
    duration_s: Optional[int]
    distance_m: Optional[float]
    elevation_m: Optional[float]
    is_cycling: bool
    elapsed_s: Optional[int] = None


@dataclass
class ActivityPage:
    activities: list[ListedActivity]
    next_cursor: Optional[dict] = None
    done: bool = False


@dataclass
class TrackPayload:
    gpx_bytes: bytes
    name: str
    sport_type: str
    started_at: Optional[datetime] = None
    duration_s: Optional[int] = None
    elapsed_s: Optional[int] = None
    distance_m: Optional[float] = None
    elevation_m: Optional[float] = None


@dataclass
class ProbeResult:
    needs_sync: bool
    newest_external_id: Optional[str] = None
    newest_started_at: Optional[datetime] = None
    sample_ids: list[str] = field(default_factory=list)


class ActivityProvider(Protocol):
    slug: str

    @property
    def is_configured(self) -> bool: ...

    def authorize_url(self, state: str, redirect_uri: str) -> str: ...

    def exchange_code(self, code: str, redirect_uri: str) -> OAuthTokens: ...

    def refresh(self, refresh_token: str) -> OAuthTokens: ...

    def list_activities(self, access_token: str, cursor: Optional[dict]) -> ActivityPage: ...

    def fetch_track(self, access_token: str, listed: ListedActivity) -> TrackPayload: ...

    def probe_changes(self, access_token: str, watermark: Optional[dict]) -> ProbeResult: ...

    def get_activity(self, access_token: str, external_id: str) -> ListedActivity: ...
