import os
from typing import Optional

from pydantic_settings import BaseSettings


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
    # Shared admin (learnfromdata shared/admin/SPEC.md): only requests with this key get in
    # (private.learnfromdata.ai adds it); empty refuses every admin request.
    ADMIN_GATEWAY_KEY: str = ""
    ADMIN_GATEWAY_USER_EMAIL: str = ""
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

    # The web app's example map for visitors who are not signed in (GET /example/*): this
    # rider's travels and the rides in them, read-only, without photos. Empty: no example.
    EXAMPLE_PROFILE_ID: Optional[str] = None
    # learnfromdata.ai's Ride Map signs riders in with the site's Google login: its nginx sends this
    # key and the signed-in email to POST /site/session. Empty refuses every site sign-in.
    SITE_GATEWAY_KEY: str = ""

    # Strava OAuth
    STRAVA_CLIENT_ID: Optional[str] = None
    STRAVA_CLIENT_SECRET: Optional[str] = None

    # Komoot OAuth (partner API — optional)
    KOMOOT_CLIENT_ID: Optional[str] = None
    KOMOOT_CLIENT_SECRET: Optional[str] = None

    # GraphHopper Directions (route builder preview)
    GRAPHHOPPER_API_KEY: Optional[str] = None

    # Files (images, ride media, GPX): app.services.media, MEDIA_* variables.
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

