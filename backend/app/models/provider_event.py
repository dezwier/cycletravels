from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import Column, DateTime, String, Text
from sqlalchemy.dialects.postgresql import JSONB, UUID

from app.db.session import Base

EVENT_PENDING = "pending"
EVENT_PROCESSED = "processed"
EVENT_FAILED = "failed"


def utcnow():
    return datetime.now(timezone.utc)


class ProviderEvent(Base):
    __tablename__ = "provider_event"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid4, index=True)
    provider = Column(String(32), nullable=False, index=True)
    external_user_id = Column(String(128), nullable=True, index=True)
    object_type = Column(String(32), nullable=False)
    object_id = Column(String(128), nullable=False)
    aspect_type = Column(String(32), nullable=False)
    status = Column(String(16), nullable=False, default=EVENT_PENDING, index=True)
    payload = Column(JSONB, nullable=True)
    error_message = Column(Text, nullable=True)
    created_at = Column(DateTime, default=utcnow, nullable=False)
    processed_at = Column(DateTime, nullable=True)
