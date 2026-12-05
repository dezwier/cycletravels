from pydantic_settings import BaseSettings
from typing import Optional
import os


class Settings(BaseSettings):
    # Database
    # Railway automatically provides DATABASE_URL - this is required for Railway deployment
    # For local development, set SQLALCHEMY_DATABASE_URI environment variable
    DATABASE_URL: Optional[str] = None
    SQLALCHEMY_DATABASE_URI: Optional[str] = None
    
    @property
    def database_uri(self) -> str:
        """Get database URI, prioritizing Railway's DATABASE_URL"""
        # Railway provides DATABASE_URL - this is the primary source
        database_url = self.DATABASE_URL or os.getenv("DATABASE_URL")
        if database_url:
            if database_url.startswith("postgres://"):
                database_url = database_url.replace("postgres://", "postgresql://", 1)
            return database_url
        
        # Only use local database if explicitly set (for local development)
        sqlalchemy_uri = self.SQLALCHEMY_DATABASE_URI or os.getenv("SQLALCHEMY_DATABASE_URI")
        if sqlalchemy_uri:
            return sqlalchemy_uri
        
        # No database configured - raise error
        raise ValueError(
            "No database connection configured. "
            "Railway provides DATABASE_URL automatically. "
            "For local development, set SQLALCHEMY_DATABASE_URI environment variable."
        )
    
    # API
    API_V1_STR: str = "/api/v1"
    PROJECT_NAME: str = "CycleTravels"
    # Force update (learnfromdata shared/app_update/SPEC.md): oldest app version
    # that may run. Empty blocks nothing.
    MIN_APP_VERSION: str = ""
    # Crash reporting (learnfromdata shared/errors/SPEC.md): Sentry DSN. Empty = off.
    SENTRY_DSN: str = ""
    
    # Security
    SECRET_KEY: str = "your-secret-key-here-change-in-production"
    ALGORITHM: str = "HS256"
    # Long-lived JWT for the mobile app (no refresh-token flow yet).
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60 * 24 * 7  # 7 days; the app renews it at launch

    # Public API origin used in OAuth redirect URIs (falls back to the request host)
    PUBLIC_BASE_URL: Optional[str] = None
    APP_DEEP_LINK_SCHEME: str = "cycletravels"

    # Strava OAuth
    STRAVA_CLIENT_ID: Optional[str] = None
    STRAVA_CLIENT_SECRET: Optional[str] = None

    # Komoot OAuth (partner API — optional)
    KOMOOT_CLIENT_ID: Optional[str] = None
    KOMOOT_CLIENT_SECRET: Optional[str] = None

    # GraphHopper Directions (route builder preview)
    GRAPHHOPPER_API_KEY: Optional[str] = None

    # GPX object storage (Railway Bucket / S3-compatible). Local disk is the fallback.
    S3_ENDPOINT: Optional[str] = None
    S3_BUCKET: Optional[str] = None
    S3_ACCESS_KEY: Optional[str] = None
    S3_SECRET_KEY: Optional[str] = None
    S3_REGION: str = "auto"
    GPX_STORAGE_PATH: str = os.getenv(
        "GPX_STORAGE_PATH",
        "/data/gpx" if os.path.exists("/data") else "./uploads/gpx",
    )

    # Image storage
    # Railway volumes are mounted at /data, use that if available, otherwise use local storage
    IMAGE_STORAGE_PATH: str = os.getenv("IMAGE_STORAGE_PATH", "/data/uploads" if os.path.exists("/data") else "./uploads")
    MAX_IMAGE_SIZE_MB: int = 10
    MAX_VIDEO_SIZE_MB: int = 80
    ALLOWED_IMAGE_EXTENSIONS: list = [".jpg", ".jpeg", ".png", ".gif", ".webp"]

    ACTIVITY_SYNC_POLL_INTERVAL_S: float = 5.0
    ACTIVITY_SYNC_STALE_MINUTES: int = 20
    ACTIVITY_SYNC_CHECK_COOLDOWN_MINUTES: int = 12
    ACTIVITY_SYNC_SWEEP_HOURS: float = 6.0
    STRAVA_WEBHOOK_VERIFY_TOKEN: Optional[str] = None
    MAX_GPX_UPLOAD_MB: int = 25
    
    class Config:
        env_file = ".env"
        case_sensitive = True


settings = Settings()

