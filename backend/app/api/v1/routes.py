from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from app.core.dependencies import get_db
from app.schemas.route import Route, RouteCreate
from app.services.route import create_route, get_route
from uuid import UUID

router = APIRouter()


@router.post("/routes", response_model=Route, status_code=201)
def create_route_endpoint(
    route: RouteCreate,
    db: Session = Depends(get_db)
):
    """Create a new route"""
    return create_route(db=db, route=route)


@router.get("/routes/{route_id}", response_model=Route)
def get_route_endpoint(
    route_id: UUID,
    db: Session = Depends(get_db)
):
    """Get a route by ID"""
    route = get_route(db=db, route_id=route_id)
    if not route:
        raise HTTPException(status_code=404, detail="Route not found")
    return route

