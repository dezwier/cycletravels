from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import Column, DateTime, ForeignKey, String, UniqueConstraint
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import relationship

from app.db.session import Base


def utcnow():
    return datetime.now(timezone.utc)


class ConnectedAccount(Base):
    __tablename__ = "connected_account"
    __table_args__ = (
        UniqueConstraint("profile_id", "provider", name="uq_connected_account_profile_provider"),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid4, index=True)
    profile_id = Column(UUID(as_uuid=True), ForeignKey("profiles.id"), nullable=False, index=True)
    provider = Column(String(32), nullable=False)
    external_user_id = Column(String(128), nullable=True)
    display_name = Column(String(255), nullable=True)
    access_token_encrypted = Column(String(2048), nullable=True)
    refresh_token_encrypted = Column(String(2048), nullable=True)
    token_expires_at = Column(DateTime, nullable=True)
    scopes = Column(String(255), nullable=True)
    cursor = Column(JSONB, nullable=True)
    last_synced_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, default=utcnow, nullable=False)
    updated_at = Column(DateTime, default=utcnow, onupdate=utcnow, nullable=False)

    profile = relationship("Profile", back_populates="connected_accounts")
