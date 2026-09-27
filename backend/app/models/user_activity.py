from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import Column, DateTime, Float, ForeignKey, Integer, String, UniqueConstraint
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import relationship

from app.db.session import Base


def utcnow():
    return datetime.now(timezone.utc)


class UserActivity(Base):
    __tablename__ = "user_activity"
    __table_args__ = (
        UniqueConstraint(
            "profile_id", "provider", "external_id",
            name="uq_user_activity_profile_provider_external",
        ),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid4, index=True)
    profile_id = Column(UUID(as_uuid=True), ForeignKey("profiles.id"), nullable=False, index=True)
    provider = Column(String(32), nullable=False, index=True)
    external_id = Column(String(128), nullable=False)
    name = Column(String(255), nullable=True)
    sport_type = Column(String(64), nullable=True)
    started_at = Column(DateTime, nullable=True, index=True)
    duration_s = Column(Integer, nullable=True)
    elapsed_s = Column(Integer, nullable=True)
    distance_m = Column(Float, nullable=True)
    elevation_m = Column(Float, nullable=True)
    start_lat = Column(Float, nullable=True)
    start_lng = Column(Float, nullable=True)
    country_code = Column(String(2), nullable=True, index=True)
    min_lat = Column(Float, nullable=True)
    max_lat = Column(Float, nullable=True)
    min_lng = Column(Float, nullable=True)
    max_lng = Column(Float, nullable=True)
    geometry_simplified = Column(JSONB, nullable=True)
    elevation_profile = Column(JSONB, nullable=True)
    elevation_loss_m = Column(Float, nullable=True)
    hr_profile = Column(JSONB, nullable=True)
    power_profile = Column(JSONB, nullable=True)
    speed_profile = Column(JSONB, nullable=True)
    source_contributions = Column(JSONB, nullable=True)
    surface_mix = Column(JSONB, nullable=True)
    surface_profile = Column(JSONB, nullable=True)
    gpx_storage_key = Column(String(500), nullable=True)
    content_hash = Column(String(64), nullable=True, index=True)
    duplicate_of_id = Column(UUID(as_uuid=True), ForeignKey("user_activity.id"), nullable=True)
    visibility = Column(String(16), nullable=False, default="private")
    created_at = Column(DateTime, default=utcnow, nullable=False)
    story_id = Column(
        UUID(as_uuid=True),
        ForeignKey("stories.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )

    profile = relationship("Profile", back_populates="activities")
    duplicate_of = relationship("UserActivity", remote_side=[id], uselist=False)
    story = relationship("Story", back_populates="activities")
