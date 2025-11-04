from sqlalchemy import Column, ForeignKey
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship
from app.db.session import Base


class RouteProfile(Base):
    """Many-to-many association table linking Route and Profile"""
    __tablename__ = "route_profile"

    route_id = Column(UUID(as_uuid=True), ForeignKey("routes.id"), primary_key=True)
    profile_id = Column(UUID(as_uuid=True), ForeignKey("profiles.id"), primary_key=True)

    # Relationships
    route = relationship("Route", back_populates="profiles")
    profile = relationship("Profile", back_populates="routes")

