from sqlalchemy import Column, Integer, String, Text, Date, Float
from sqlalchemy.orm import relationship
from sqlalchemy.dialects.postgresql import UUID
from app.db.session import Base
import uuid


class Profile(Base):
    __tablename__ = "profiles"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4, index=True)
    email = Column(String(255), unique=True, nullable=False, index=True)
    # Firebase Auth holds credentials (learnfromdata shared/account/SPEC.md).
    firebase_uid = Column(String(128), unique=True, nullable=True, index=True)
    # Pre-Firebase password hash, only read by scripts/import_firebase_users.py.
    hashed_password = Column(String(255), nullable=True)
    user = Column(String(255), nullable=False)
    full_name = Column(String(255), nullable=True)
    bio = Column(Text, nullable=True)
    image_url = Column(String(500), nullable=True)
    joined_since = Column(Date, nullable=False)
    trips_done = Column(Integer, default=0, nullable=False)
    km_ridden = Column(Float, default=0.0, nullable=False)
    elevation_done = Column(Float, default=0.0, nullable=False)  # Total elevation in meters
    countries_done = Column(Integer, default=0, nullable=False)
    days_ridden = Column(Integer, default=0, nullable=False)
    tiles_done = Column(Integer, default=0, nullable=False)
    location = Column(String(255), nullable=True)

    # Many-to-many relationship with Route
    routes = relationship("RouteProfile", back_populates="profile", cascade="all, delete-orphan")
    
    # Many-to-many relationship with Guide
    guides = relationship("GuideProfile", back_populates="profile", cascade="all, delete-orphan")
    
    # Many-to-many relationship with Story
    stories = relationship("StoryProfile", back_populates="profile", cascade="all, delete-orphan")
    
    # One-to-many relationship with Message
    messages = relationship("Message", back_populates="profile", cascade="all, delete-orphan")

    connected_accounts = relationship(
        "ConnectedAccount", back_populates="profile", cascade="all, delete-orphan"
    )
    activities = relationship(
        "UserActivity", back_populates="profile", cascade="all, delete-orphan"
    )
    sync_jobs = relationship(
        "ActivitySyncJob", back_populates="profile", cascade="all, delete-orphan"
    )