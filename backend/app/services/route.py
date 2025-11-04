from sqlalchemy.orm import Session
from app.models.route import Route
from app.schemas.route import RouteCreate
from uuid import UUID
from typing import List


def create_route(db: Session, route: RouteCreate) -> Route:
    """Create a new route"""
    db_route = Route(**route.model_dump())
    db.add(db_route)
    db.commit()
    db.refresh(db_route)
    return db_route


def get_route(db: Session, route_id: UUID) -> Route | None:
    """Get a route by ID"""
    return db.query(Route).filter(Route.id == route_id).first()


def get_all_routes(db: Session) -> List[Route]:
    """Get all routes"""
    return db.query(Route).all()

