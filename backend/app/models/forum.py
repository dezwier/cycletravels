from sqlalchemy import Column, String, Text, Date
from sqlalchemy.orm import relationship
from sqlalchemy.dialects.postgresql import UUID
from app.db.session import Base
import uuid


class Forum(Base):
    __tablename__ = "forum"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4, index=True)
    title = Column(String(255), nullable=False)
    description = Column(Text, nullable=True)
    date_opened = Column(Date, nullable=False)

    # One-to-many relationship with Topic
    topics = relationship("Topic", back_populates="forum", cascade="all, delete-orphan")

