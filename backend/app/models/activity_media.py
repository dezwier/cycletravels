from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import Column, DateTime, ForeignKey, Integer, String
from sqlalchemy.dialects.postgresql import UUID

from app.db.session import Base


def utcnow():
    return datetime.now(timezone.utc)


class ActivityMedia(Base):
    __tablename__ = "activity_media"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid4)
    activity_id = Column(
        UUID(as_uuid=True),
        ForeignKey("user_activity.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    profile_id = Column(
        UUID(as_uuid=True),
        ForeignKey("profiles.id"),
        nullable=False,
        index=True,
    )
    kind = Column(String(16), nullable=False)
    filename = Column(String(255), nullable=False, unique=True)
    source_asset_id = Column(String(512), nullable=True)
    sort_order = Column(Integer, nullable=False, default=0, server_default="0")
    captured_at = Column(DateTime, nullable=True, index=True)
    created_at = Column(DateTime, default=utcnow, nullable=False)
