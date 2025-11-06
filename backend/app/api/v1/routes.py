from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from app.core.dependencies import get_db
from app.schemas.route import Route, RouteCreate, RouteUpdate, RouteWithAuthor, AuthorInfo
from app.schemas.route_profile import RouteProfileCreate
from app.services.route import create_route, create_route_profile, get_route_with_author, get_all_routes_with_authors, update_route, delete_route
from uuid import UUID
from typing import List

router = APIRouter()


@router.post("/routes", response_model=Route, status_code=201)
def create_route_endpoint(
    route: RouteCreate,
    profile_id: UUID,
    db: Session = Depends(get_db)
):
    """Create a new route and associate it with a profile"""
    # Create the route
    created_route = create_route(db=db, route=route)
    
    # Create the route_profile association
    route_profile_create = RouteProfileCreate(
        route_id=created_route.id,
        profile_id=profile_id
    )
    create_route_profile(db=db, route_profile=route_profile_create)
    
    return created_route


@router.get("/routes", response_model=List[RouteWithAuthor])
def get_all_routes_endpoint(
    db: Session = Depends(get_db)
):
    """Get all routes with their authors (no authentication required)"""
    routes = get_all_routes_with_authors(db=db)
    
    # Transform to RouteWithAuthor format
    result = []
    for route in routes:
        author = None
        # Get the first profile as author (since it's many-to-many, we take the first one)
        if route.profiles and len(route.profiles) > 0:
            profile = route.profiles[0].profile
            author = AuthorInfo(
                id=profile.id,
                name=profile.user,
                image_url=profile.image_url
            )
        
        route_with_author = RouteWithAuthor(
            id=route.id,
            title=route.title,
            subtitle=route.subtitle,
            summary=route.summary,
            intro=route.intro,
            text=route.text,
            country=route.country,
            length=route.length,
            elevation=route.elevation,
            difficulty=route.difficulty,
            time_updated=route.time_updated,
            image_url=route.image_url,
            gpx_url=route.gpx_url,
            latitude=route.latitude,
            longitude=route.longitude,
            category=route.category,
            author=author
        )
        result.append(route_with_author)
    
    return result


@router.get("/routes/{route_id}", response_model=RouteWithAuthor)
def get_route_endpoint(
    route_id: UUID,
    db: Session = Depends(get_db)
):
    """Get a route by ID with author information"""
    route = get_route_with_author(db=db, route_id=route_id)
    if not route:
        raise HTTPException(status_code=404, detail="Route not found")
    
    # Transform to RouteWithAuthor format
    author = None
    if route.profiles and len(route.profiles) > 0:
        profile = route.profiles[0].profile
        author = AuthorInfo(
            id=profile.id,
            name=profile.user,
            image_url=profile.image_url
        )
    
    return RouteWithAuthor(
        id=route.id,
        title=route.title,
        subtitle=route.subtitle,
        summary=route.summary,
        intro=route.intro,
        text=route.text,
        country=route.country,
        length=route.length,
        elevation=route.elevation,
        difficulty=route.difficulty,
        time_updated=route.time_updated,
        image_url=route.image_url,
        gpx_url=route.gpx_url,
        latitude=route.latitude,
        longitude=route.longitude,
        category=route.category,
        author=author
    )


@router.put("/routes/{route_id}", response_model=Route)
def update_route_endpoint(
    route_id: UUID,
    route_update: RouteUpdate,
    db: Session = Depends(get_db)
):
    """Update a route by ID"""
    updated_route = update_route(db=db, route_id=route_id, route_update=route_update)
    if not updated_route:
        raise HTTPException(status_code=404, detail="Route not found")
    return updated_route


@router.delete("/routes/{route_id}", status_code=204)
def delete_route_endpoint(
    route_id: UUID,
    db: Session = Depends(get_db)
):
    """Delete a route by ID"""
    deleted = delete_route(db=db, route_id=route_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Route not found")
    return None

