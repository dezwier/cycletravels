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
    
    # Security
    SECRET_KEY: str = "your-secret-key-here-change-in-production"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60 * 24 * 8  # 8 days
    
    # Image storage
    # Railway volumes are mounted at /data, use that if available, otherwise use local storage
    IMAGE_STORAGE_PATH: str = os.getenv("IMAGE_STORAGE_PATH", "/data/uploads" if os.path.exists("/data") else "./uploads")
    MAX_IMAGE_SIZE_MB: int = 10
    ALLOWED_IMAGE_EXTENSIONS: list = [".jpg", ".jpeg", ".png", ".gif", ".webp"]
    
    class Config:
        env_file = ".env"
        case_sensitive = True


settings = Settings()

