"""
Startup script to initialize database tables on first run
"""
from app.db.session import engine, Base
from app.db.base import *  # Import all models
import logging

logger = logging.getLogger(__name__)


def init_db():
    """Create all database tables if they don't exist"""
    try:
        logger.info("Creating database tables...")
        Base.metadata.create_all(bind=engine)
        logger.info("Database tables created successfully!")
    except Exception as e:
        logger.error(f"Error creating database tables: {e}")
        # Don't raise - let app start even if DB connection fails
        # This allows Railway to start the service before DB is ready

