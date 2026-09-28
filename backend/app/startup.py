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


def _ensure_story_activity_link():
    inspector = inspect(engine)
    tables = set(inspector.get_table_names())
    if "stories" in tables:
        story_columns = {column["name"] for column in inspector.get_columns("stories")}
        if "route_color" not in story_columns:
            with engine.begin() as connection:
                connection.execute(text("ALTER TABLE stories ADD COLUMN route_color VARCHAR(7)"))
            logger.info("Added stories.route_color")
    if "user_activity" not in tables:
        return
    columns = {column["name"] for column in inspector.get_columns("user_activity")}
    if "story_id" in columns:
        return
    with engine.begin() as connection:
        if engine.dialect.name == "postgresql":
            connection.execute(text("ALTER TABLE user_activity ADD COLUMN story_id UUID"))
            connection.execute(
                text(
                    "CREATE INDEX IF NOT EXISTS ix_user_activity_story_id "
                    "ON user_activity (story_id)"
                )
            )
            connection.execute(
                text(
                    "ALTER TABLE user_activity ADD CONSTRAINT user_activity_story_id_fkey "
                    "FOREIGN KEY (story_id) REFERENCES stories (id) ON DELETE SET NULL"
                )
            )
        else:
            connection.execute(text("ALTER TABLE user_activity ADD COLUMN story_id VARCHAR(36)"))
    logger.info("Added user_activity.story_id")


def _ensure_story_sort_order():
    inspector = inspect(engine)
    if "stories" not in inspector.get_table_names():
        return
    columns = {column["name"] for column in inspector.get_columns("stories")}
    if "sort_order" in columns:
        return
    with engine.begin() as connection:
        connection.execute(text("ALTER TABLE stories ADD COLUMN sort_order INTEGER"))
        if engine.dialect.name == "postgresql":
            connection.execute(
                text(
                    "CREATE INDEX IF NOT EXISTS ix_stories_sort_order "
                    "ON stories (sort_order)"
                )
            )
    logger.info("Added stories.sort_order")


def _ensure_route_gpx_fields():
    inspector = inspect(engine)
    if "routes" not in inspector.get_table_names():
        return
    columns = {column["name"] for column in inspector.get_columns("routes")}
    statements: list[str] = []
    if "gpx_storage_key" not in columns:
        statements.append("ALTER TABLE routes ADD COLUMN gpx_storage_key VARCHAR(500)")
    if "geometry_simplified" not in columns:
        if engine.dialect.name == "postgresql":
            statements.append("ALTER TABLE routes ADD COLUMN geometry_simplified JSONB")
        else:
            statements.append("ALTER TABLE routes ADD COLUMN geometry_simplified TEXT")
    if "distance_m" not in columns:
        statements.append("ALTER TABLE routes ADD COLUMN distance_m FLOAT")
    if "duration_s" not in columns:
        statements.append("ALTER TABLE routes ADD COLUMN duration_s INTEGER")
    if "elevation_gain_m" not in columns:
        statements.append("ALTER TABLE routes ADD COLUMN elevation_gain_m FLOAT")
    if "elevation_loss_m" not in columns:
        statements.append("ALTER TABLE routes ADD COLUMN elevation_loss_m FLOAT")
    if "min_lat" not in columns:
        statements.append("ALTER TABLE routes ADD COLUMN min_lat FLOAT")
    if "max_lat" not in columns:
        statements.append("ALTER TABLE routes ADD COLUMN max_lat FLOAT")
    if "min_lng" not in columns:
        statements.append("ALTER TABLE routes ADD COLUMN min_lng FLOAT")
    if "max_lng" not in columns:
        statements.append("ALTER TABLE routes ADD COLUMN max_lng FLOAT")
    if not statements:
        return
    with engine.begin() as connection:
        for statement in statements:
            connection.execute(text(statement))
        if engine.dialect.name == "postgresql" and "gpx_storage_key" not in columns:
            connection.execute(
                text(
                    "CREATE INDEX IF NOT EXISTS ix_routes_gpx_storage_key "
                    "ON routes (gpx_storage_key)"
                )
            )
    logger.info("Added routes GPX storage columns")


def _ensure_sync_job_modes():
    inspector = inspect(engine)
    tables = set(inspector.get_table_names())
    if "activity_sync_job" in tables:
        columns = {column["name"] for column in inspector.get_columns("activity_sync_job")}
        statements: list[str] = []
        if "mode" not in columns:
            statements.append(
                "ALTER TABLE activity_sync_job ADD COLUMN mode VARCHAR(16) DEFAULT 'delta' NOT NULL"
            )
        if "priority" not in columns:
            statements.append(
                "ALTER TABLE activity_sync_job ADD COLUMN priority INTEGER DEFAULT 0 NOT NULL"
            )
        if "message" not in columns:
            statements.append("ALTER TABLE activity_sync_job ADD COLUMN message TEXT")
        if statements:
            with engine.begin() as connection:
                for statement in statements:
                    connection.execute(text(statement))
            logger.info("Added activity_sync_job mode columns")
    if "provider_event" not in tables:
        Base.metadata.create_all(bind=engine, tables=[Base.metadata.tables["provider_event"]])
        logger.info("Created provider_event table")


def _ensure_speed_profile():
    inspector = inspect(engine)
    if "user_activity" not in inspector.get_table_names():
        return
    columns = {column["name"] for column in inspector.get_columns("user_activity")}
    if "speed_profile" in columns:
        return
    column_type = "JSONB" if engine.dialect.name == "postgresql" else "TEXT"
    with engine.begin() as connection:
        connection.execute(text(f"ALTER TABLE user_activity ADD COLUMN speed_profile {column_type}"))
    logger.info("Added user_activity.speed_profile")


def _ensure_elapsed_s():
    inspector = inspect(engine)
    if "user_activity" not in inspector.get_table_names():
        return
    columns = {column["name"] for column in inspector.get_columns("user_activity")}
    if "elapsed_s" in columns:
        return
    with engine.begin() as connection:
        connection.execute(text("ALTER TABLE user_activity ADD COLUMN elapsed_s INTEGER"))
    logger.info("Added user_activity.elapsed_s")


def _ensure_media_source_asset_id():
    inspector = inspect(engine)
    if "activity_media" not in inspector.get_table_names():
        return
    columns = {column["name"] for column in inspector.get_columns("activity_media")}
    if "source_asset_id" in columns:
        return
    with engine.begin() as connection:
        connection.execute(
            text("ALTER TABLE activity_media ADD COLUMN source_asset_id VARCHAR(512)")
        )
    logger.info("Added activity_media.source_asset_id")


def _ensure_media_sort_order():
    inspector = inspect(engine)
    if "activity_media" not in inspector.get_table_names():
        return
    columns = {column["name"] for column in inspector.get_columns("activity_media")}
    if "sort_order" in columns:
        return
    with engine.begin() as connection:
        connection.execute(
            text(
                "ALTER TABLE activity_media "
                "ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0"
            )
        )
        if engine.dialect.name == "postgresql":
            connection.execute(
                text(
                    "CREATE INDEX IF NOT EXISTS ix_activity_media_sort_order "
                    "ON activity_media (sort_order)"
                )
            )
    logger.info("Added activity_media.sort_order")


def init_db():
    """Create all database tables if they don't exist"""
    try:
        logger.info("Creating database tables...")
        Base.metadata.create_all(bind=engine)
        _ensure_activity_country_code()
        _ensure_story_activity_link()
        _ensure_story_sort_order()
        _ensure_route_gpx_fields()
        _ensure_sync_job_modes()
        _ensure_speed_profile()
        _ensure_elapsed_s()
        _ensure_media_source_asset_id()
        _ensure_media_sort_order()
        logger.info("Database tables created successfully!")
    except Exception as e:
        logger.error(f"Error creating database tables: {e}")
        # Don't raise - let app start even if DB connection fails
        # This allows Railway to start the service before DB is ready
