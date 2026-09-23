from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import Column, DateTime, ForeignKey, Integer, String, Text
from sqlalchemy.dialects.postgresql import JSONB, UUID

from app.db.session import Base

STATUS_PENDING = "pending"
STATUS_RUNNING = "running"
STATUS_COMPLETED = "completed"
STATUS_FAILED = "failed"

OPEN_STATUSES = (STATUS_PENDING, STATUS_RUNNING)


def utcnow():
    return datetime.now(timezone.utc)


class ActivityIngestBatch(Base):
    """One client-uploaded workout waiting for the sync worker."""

    __tablename__ = "activity_ingest_batch"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid4, index=True)
    profile_id = Column(UUID(as_uuid=True), ForeignKey("profiles.id"), nullable=False, index=True)
    provider = Column(String(32), nullable=False, index=True)
    status = Column(String(16), nullable=False, default=STATUS_PENDING, index=True)
    payload = Column(JSONB, nullable=True)
    error_message = Column(Text, nullable=True)
    imported_count = Column(Integer, nullable=False, default=0)
    duplicate_count = Column(Integer, nullable=False, default=0)
    failed_count = Column(Integer, nullable=False, default=0)
    created_at = Column(DateTime, default=utcnow, nullable=False)
    started_at = Column(DateTime, nullable=True)
    finished_at = Column(DateTime, nullable=True)
