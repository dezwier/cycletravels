"""
Startup script to initialize database tables on first run
"""
from app.db.session import engine, Base
from app.db.base import *  # Import all models
import logging

from sqlalchemy import inspect, text

logger = logging.getLogger(__name__)


def _ensure_activity_country_code():
    inspector = inspect(engine)
    if "user_activity" not in inspector.get_table_names():
        return
    columns = {column["name"] for column in inspector.get_columns("user_activity")}
    if "country_code" in columns:
        return
    with engine.begin() as connection:
        connection.execute(text("ALTER TABLE user_activity ADD COLUMN country_code VARCHAR(2)"))
        if engine.dialect.name == "postgresql":
            connection.execute(
                text(
                    "CREATE INDEX IF NOT EXISTS ix_user_activity_country_code "
                    "ON user_activity (country_code)"
                )
            )
    logger.info("Added user_activity.country_code")


def init_db():
    """Create all database tables if they don't exist"""
    try:
        logger.info("Creating database tables...")
        Base.metadata.create_all(bind=engine)
        _ensure_activity_country_code()
        logger.info("Database tables created successfully!")
    except Exception as e:
        logger.error(f"Error creating database tables: {e}")
        # Don't raise - let app start even if DB connection fails
        # This allows Railway to start the service before DB is ready
