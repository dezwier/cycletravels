from sqlalchemy import Column, String, Text, DateTime
from sqlalchemy.orm import relationship
from sqlalchemy.dialects.postgresql import UUID
from app.db.session import Base
from datetime import datetime, timezone
import uuid


def utcnow():
    """Helper function to get current UTC datetime"""
    return datetime.now(timezone.utc)


class Guide(Base):
    __tablename__ = "guides"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4, index=True)
    title = Column(String(255), nullable=False)
    summary = Column(Text, nullable=True)
    text = Column(Text, nullable=True)
    time_updated = Column(DateTime, default=utcnow, nullable=False, onupdate=utcnow)
    image_url = Column(String(500), nullable=True)

    # Many-to-many relationship with Profile
    profiles = relationship("GuideProfile", back_populates="guide", cascade="all, delete-orphan")

