from sqlalchemy import Column, String, Text, Float, DateTime, ForeignKey, Integer
from sqlalchemy.orm import backref, relationship
from sqlalchemy.dialects.postgresql import UUID
from app.db.session import Base
from datetime import datetime, timezone
import uuid


def utcnow():
    """Helper function to get current UTC datetime"""
    return datetime.now(timezone.utc)


class Story(Base):
    __tablename__ = "stories"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4, index=True)
    title = Column(String(255), nullable=False)
    summary = Column(Text, nullable=True)
    text = Column(Text, nullable=True)
    time_updated = Column(DateTime, default=utcnow, nullable=False, onupdate=utcnow)
    latitude = Column(Float, nullable=False)
    longitude = Column(Float, nullable=False)
    route_id = Column(UUID(as_uuid=True), ForeignKey("routes.id"), nullable=True)
    image_url = Column(String(500), nullable=True)
    route_color = Column(String(7), nullable=True)
    sort_order = Column(Integer, nullable=True, index=True)
    kind = Column(String(16), nullable=False, default="travel", server_default="travel")

    # Many-to-many relationship with Profile
    profiles = relationship("StoryProfile", back_populates="story", cascade="all, delete-orphan")
    
    # Optional relationship with Route
    route = relationship(
        "Route",
        foreign_keys=[route_id],
        backref=backref("featured_stories", foreign_keys=[route_id]),
    )
    activities = relationship(
        "UserActivity",
        back_populates="story",
        passive_deletes=True,
    )

