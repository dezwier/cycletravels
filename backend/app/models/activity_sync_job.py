from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import Boolean, Column, DateTime, ForeignKey, Integer, String, Text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import relationship

from app.db.session import Base

STATUS_PENDING = "pending"
STATUS_RUNNING = "running"
STATUS_CANCELLING = "cancelling"
STATUS_CANCELLED = "cancelled"
STATUS_COMPLETED = "completed"
STATUS_FAILED = "failed"

ACTIVE_STATUSES = (STATUS_PENDING, STATUS_RUNNING, STATUS_CANCELLING)


def utcnow():
    return datetime.now(timezone.utc)


class ActivitySyncJob(Base):
    __tablename__ = "activity_sync_job"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid4, index=True)
    profile_id = Column(UUID(as_uuid=True), ForeignKey("profiles.id"), nullable=False, index=True)
    provider = Column(String(32), nullable=False, index=True)
    status = Column(String(16), nullable=False, default=STATUS_PENDING, index=True)
    mode = Column(String(16), nullable=False, default="delta")
    priority = Column(Integer, nullable=False, default=0)
    message = Column(Text, nullable=True)
    cancel_requested = Column(Boolean, nullable=False, default=False)
    cursor = Column(JSONB, nullable=True)
    discovered_count = Column(Integer, nullable=False, default=0)
    imported_count = Column(Integer, nullable=False, default=0)
    skipped_duplicate_count = Column(Integer, nullable=False, default=0)
    skipped_non_cycling_count = Column(Integer, nullable=False, default=0)
    failed_count = Column(Integer, nullable=False, default=0)
    rate_limited_until = Column(DateTime, nullable=True)
    error_message = Column(Text, nullable=True)
    worker_id = Column(String(64), nullable=True)
    attempts = Column(Integer, nullable=False, default=0)
    created_at = Column(DateTime, default=utcnow, nullable=False)
    updated_at = Column(DateTime, default=utcnow, onupdate=utcnow, nullable=False)
    started_at = Column(DateTime, nullable=True)
    finished_at = Column(DateTime, nullable=True)

    profile = relationship("Profile", back_populates="sync_jobs")
