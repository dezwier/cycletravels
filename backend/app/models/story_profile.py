from sqlalchemy import Column, ForeignKey
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.db.session import Base


class StoryProfile(Base):
    """Many-to-many association table linking Story and Profile"""
    __tablename__ = "story_profile"

    story_id = Column(UUID(as_uuid=True), ForeignKey("stories.id"), primary_key=True)
    profile_id = Column(UUID(as_uuid=True), ForeignKey("profiles.id"), primary_key=True)

    # Relationships
    story = relationship("Story", back_populates="profiles")
    profile = relationship("Profile", back_populates="stories")

