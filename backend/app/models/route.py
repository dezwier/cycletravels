from sqlalchemy import Column, String, Text, Date, Float
from sqlalchemy.orm import relationship
from sqlalchemy.dialects.postgresql import UUID
from app.db.session import Base
import uuid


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
    startdate = Column(Date, nullable=True)
    image_url = Column(String(500), nullable=True)

    # Many-to-many relationship with Profile
    profiles = relationship("RouteProfile", back_populates="route", cascade="all, delete-orphan")

