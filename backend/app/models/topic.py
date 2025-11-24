from sqlalchemy import Column, String, Text, DateTime, ForeignKey
from sqlalchemy.orm import relationship
from sqlalchemy.dialects.postgresql import UUID
from app.db.session import Base
from datetime import datetime, timezone
import uuid


def utcnow():
    """Helper function to get current UTC datetime"""
    return datetime.now(timezone.utc)


class Topic(Base):
    __tablename__ = "forum_topic"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4, index=True)
    title = Column(String(255), nullable=False)
    description = Column(Text, nullable=True)
    timestamp_opened = Column(DateTime, default=utcnow, nullable=False)
    forum_id = Column(UUID(as_uuid=True), ForeignKey("forum.id"), nullable=False, index=True)

    # Many-to-one relationship with Forum
    forum = relationship("Forum", back_populates="topics")
    
    # One-to-many relationship with Message
    messages = relationship("Message", back_populates="topic", cascade="all, delete-orphan")

