from sqlalchemy import Column, ForeignKey
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.db.session import Base


class GuideProfile(Base):
    """Many-to-many association table linking Guide and Profile"""
    __tablename__ = "guide_profile"

    guide_id = Column(UUID(as_uuid=True), ForeignKey("guides.id"), primary_key=True)
    profile_id = Column(UUID(as_uuid=True), ForeignKey("profiles.id"), primary_key=True)

    # Relationships
    guide = relationship("Guide", back_populates="profiles")
    profile = relationship("Profile", back_populates="guides")
