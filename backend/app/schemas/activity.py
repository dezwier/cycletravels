from datetime import date, datetime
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
    mode: Optional[str] = None
    message: Optional[str] = None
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


class IngestPoint(BaseModel):
    lat: Optional[float] = None
    lng: Optional[float] = None
    ele: Optional[float] = None
    time: Optional[datetime] = None
    hr: Optional[float] = None
    power: Optional[float] = None


class IngestSample(BaseModel):
    t: datetime
    value: float


class IngestActivity(BaseModel):
    external_id: str
    name: Optional[str] = None
    sport_type: Optional[str] = None
    started_at: Optional[datetime] = None
    duration_s: Optional[int] = None
    distance_m: Optional[float] = None
    elevation_m: Optional[float] = None
    points: list[IngestPoint] = []
    hr_samples: list[IngestSample] = []
    power_samples: list[IngestSample] = []


class IngestRequest(BaseModel):
    activities: list[IngestActivity]


class IngestResult(BaseModel):
    imported: int
    duplicates: int
    failed: int
    errors: list[str] = []
    accepted: int = 0


class RidePeriodStats(BaseModel):
    trips: int = 0
    km: float = 0.0
    elevation_m: float = 0.0
    countries: int = 0
    days: int = 0
    tiles: int = 0
    duration_s: int = 0
    avg_kmh: float = 0.0


class YearCumulative(BaseModel):
    year: int
    cumulative_km: list[float]
    km_at_today: float


class HeatmapData(BaseModel):
    year: int
    start: str
    cells: list[Optional[float]]


class StatsCharts(BaseModel):
    today_doy: int
    years: list[YearCumulative]
    heatmaps: list[HeatmapData]


class ExplorationStats(BaseModel):
    country_codes: list[str] = []
    cells: list[list[int]] = []


class EffortRef(BaseModel):
    activity_id: UUID
    started_at: Optional[datetime] = None
    name: Optional[str] = None


class DistanceEffort(EffortRef):
    distance_m: float


class ElevationEffort(EffortRef):
    elevation_m: float


class FastestEffort(EffortRef):
    distance_m: float
    elapsed_s: float


class RollingEffort(EffortRef):
    days: int
    km: float
    ended_on: date


class BestEfforts(BaseModel):
    longest: Optional[DistanceEffort] = None
    biggest: Optional[ElevationEffort] = None
    fastest_20k: Optional[FastestEffort] = None
    fastest_50k: Optional[FastestEffort] = None
    fastest_100k: Optional[FastestEffort] = None
    km_7d: Optional[RollingEffort] = None
    km_30d: Optional[RollingEffort] = None


class EvolutionPoint(BaseModel):
    id: UUID
    started_at: datetime
    distance_m: Optional[float] = None
    elevation_m: Optional[float] = None
    avg_kmh: Optional[float] = None
    avg_hr: Optional[float] = None
    avg_power: Optional[float] = None


class ActivityStatsResponse(BaseModel):
    this_year: RidePeriodStats
    all_time: RidePeriodStats
    charts: StatsCharts
    exploration: ExplorationStats = ExplorationStats()
    best_efforts: BestEfforts = BestEfforts()
    evolution: list[EvolutionPoint] = []


class ActivityCoverMedia(BaseModel):
    kind: str
    url: str


class ActivityListItem(BaseModel):
    id: UUID
    name: Optional[str] = None
    provider: Optional[str] = None
    sport_type: Optional[str] = None
    started_at: Optional[datetime] = None
    distance_m: Optional[float] = None
    duration_s: Optional[int] = None
    elapsed_s: Optional[int] = None
    elevation_m: Optional[float] = None
    min_lat: Optional[float] = None
    max_lat: Optional[float] = None
    min_lng: Optional[float] = None
    max_lng: Optional[float] = None
    story_id: Optional[UUID] = None
    story_title: Optional[str] = None
    route_color: Optional[str] = None
    preview: Optional[list[list[float]]] = None
    media: Optional[ActivityCoverMedia] = None


class ActivityListResponse(BaseModel):
    items: list[ActivityListItem]
    next_cursor: Optional[str] = None
    total: int = 0
    distance_m: float = 0
    duration_s: int = 0


class ActivityStoryFacet(BaseModel):
    id: UUID
    title: str


class ActivityFacetsResponse(BaseModel):
    min_started_at: Optional[datetime] = None
    max_started_at: Optional[datetime] = None
    min_distance_m: Optional[float] = None
    max_distance_m: Optional[float] = None
    min_duration_s: Optional[int] = None
    max_duration_s: Optional[int] = None
    sport_types: list[str] = []
    stories: list[ActivityStoryFacet] = []
