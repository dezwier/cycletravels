from sqlalchemy import Column, Text, DateTime, ForeignKey
from sqlalchemy.orm import relationship
from sqlalchemy.dialects.postgresql import UUID
from app.db.session import Base
from datetime import datetime, timezone
import uuid


def utcnow():
    """Helper function to get current UTC datetime"""
    return datetime.now(timezone.utc)


class Message(Base):
    __tablename__ = "forum_message"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4, index=True)
    message = Column(Text, nullable=False)
    timestamp = Column(DateTime, default=utcnow, nullable=False)
    profile_id = Column(UUID(as_uuid=True), ForeignKey("profiles.id"), nullable=False, index=True)
    topic_id = Column(UUID(as_uuid=True), ForeignKey("forum_topic.id"), nullable=False, index=True)

    # Many-to-one relationship with Profile
    profile = relationship("Profile", back_populates="messages")
    
    # Many-to-one relationship with Topic
    topic = relationship("Topic", back_populates="messages")

