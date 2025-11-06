from sqlalchemy.orm import Session, joinedload
from app.models.route import Route
from app.models.route_profile import RouteProfile
from app.schemas.route import RouteCreate, RouteUpdate
from app.schemas.route_profile import RouteProfileCreate
from uuid import UUID
from typing import List


def create_route(db: Session, route: RouteCreate) -> Route:
    """Create a new route"""
    db_route = Route(**route.model_dump())
    db.add(db_route)
    db.commit()
    db.refresh(db_route)
    return db_route


def create_route_profile(db: Session, route_profile: RouteProfileCreate) -> RouteProfile:
    """Create a new route_profile association"""
    db_route_profile = RouteProfile(**route_profile.model_dump())
    db.add(db_route_profile)
    db.commit()
    db.refresh(db_route_profile)
    return db_route_profile


def get_route(db: Session, route_id: UUID) -> Route | None:
    """Get a route by ID"""
    return db.query(Route).filter(Route.id == route_id).first()


def get_route_with_author(db: Session, route_id: UUID) -> Route | None:
    """Get a route by ID with author information"""
    return db.query(Route).options(
        joinedload(Route.profiles).joinedload(RouteProfile.profile)
    ).filter(Route.id == route_id).first()


def get_all_routes_with_authors(db: Session) -> List[Route]:
    """Get all routes with their associated profiles (authors)"""
    routes = db.query(Route).options(
        joinedload(Route.profiles).joinedload(RouteProfile.profile)
    ).all()
    return routes


def get_all_routes(db: Session) -> List[Route]:
    """Get all routes"""
    return db.query(Route).all()


def update_route(db: Session, route_id: UUID, route_update: RouteUpdate) -> Route | None:
    """Update a route by ID"""
    route = get_route(db=db, route_id=route_id)
    if not route:
        return None
    
    # Update only provided fields
    update_data = route_update.model_dump(exclude_unset=True)
    for field, value in update_data.items():
        setattr(route, field, value)
    
    db.commit()
    db.refresh(route)
    return route


def delete_route(db: Session, route_id: UUID) -> bool:
    """Delete a route by ID"""
    route = get_route(db=db, route_id=route_id)
    if not route:
        return False
    db.delete(route)
    db.commit()
    return True

