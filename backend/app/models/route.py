from sqlalchemy import Column, String, Text, DateTime, Float
from sqlalchemy.orm import relationship
from sqlalchemy.dialects.postgresql import UUID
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

    # Many-to-many relationship with Profile
    profiles = relationship("RouteProfile", back_populates="route", cascade="all, delete-orphan")

