from sqlalchemy import Column, String, Text, DateTime, Float, Integer
from sqlalchemy import ForeignKey
from sqlalchemy.orm import relationship
from sqlalchemy.dialects.postgresql import JSONB, UUID
from app.db.session import Base
from datetime import datetime, timezone
import uuid


def utcnow():
    """Helper function to get current UTC datetime"""
    return datetime.now(timezone.utc)


class Route(Base):
    __tablename__ = "routes"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4, index=True)
    title = Column(String(255), nullable=False)
    subtitle = Column(String(500), nullable=True)
    summary = Column(Text, nullable=True)
    intro = Column(Text, nullable=True)
    text = Column(Text, nullable=True)
    country = Column(String(100), nullable=True)
    length = Column(Float, nullable=True)  # Distance in km
    elevation = Column(Float, nullable=True)  # Elevation gain in meters
    difficulty = Column(String(50), nullable=True)  # e.g., "Easy", "Medium", "Hard"
    time_updated = Column(DateTime, default=utcnow, nullable=True, onupdate=utcnow)
    image_url = Column(String(500), nullable=True)
    gpx_url = Column(String(500), nullable=True)
    latitude = Column(Float, nullable=True)
    longitude = Column(Float, nullable=True)
    category = Column(String(100), nullable=True)
    gpx_storage_key = Column(String(500), nullable=True)
    geometry_simplified = Column(JSONB, nullable=True)
    distance_m = Column(Float, nullable=True)
    duration_s = Column(Integer, nullable=True)
    elevation_gain_m = Column(Float, nullable=True)
    elevation_loss_m = Column(Float, nullable=True)
    min_lat = Column(Float, nullable=True)
    max_lat = Column(Float, nullable=True)
    min_lng = Column(Float, nullable=True)
    max_lng = Column(Float, nullable=True)
    waypoints = Column(JSONB, nullable=True)
    builder_prefs = Column(JSONB, nullable=True)
    elevation_profile = Column(JSONB, nullable=True)
    surface_mix = Column(JSONB, nullable=True)
    surface_profile = Column(JSONB, nullable=True)
    created_at = Column(DateTime, default=utcnow, nullable=False)
    story_id = Column(
        UUID(as_uuid=True),
        ForeignKey("stories.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )

    planned_story = relationship("Story", foreign_keys=[story_id])

    # Many-to-many relationship with Profile
    profiles = relationship("RouteProfile", back_populates="route", cascade="all, delete-orphan")

