from pydantic_settings import BaseSettings
from typing import Optional
import os


class Settings(BaseSettings):
    # Database
    # Railway provides DATABASE_URL, but we also support SQLALCHEMY_DATABASE_URI
    DATABASE_URL: Optional[str] = None
    SQLALCHEMY_DATABASE_URI: str = "postgresql://user:password@localhost/cycletravels"
    
    @property
    def database_uri(self) -> str:
        """Get database URI, prioritizing Railway's DATABASE_URL or explicit SQLALCHEMY_DATABASE_URI"""
        # Railway provides DATABASE_URL - check both the attribute and env var directly
        database_url = self.DATABASE_URL or os.getenv("DATABASE_URL")
        if database_url:
            return database_url
        # Support explicit SQLALCHEMY_DATABASE_URI
        sqlalchemy_uri = os.getenv("SQLALCHEMY_DATABASE_URI")
        if sqlalchemy_uri:
            return sqlalchemy_uri
        return self.SQLALCHEMY_DATABASE_URI
    
    # API
    API_V1_STR: str = "/api/v1"
    PROJECT_NAME: str = "CycleTravels"
    
    # Security
    SECRET_KEY: str = "your-secret-key-here-change-in-production"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60 * 24 * 8  # 8 days
    
    class Config:
        env_file = ".env"
        case_sensitive = True


settings = Settings()

