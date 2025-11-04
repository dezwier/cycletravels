from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.api.v1 import profiles, routes, guides
from app.core.config import settings

app = FastAPI(
    title=settings.PROJECT_NAME,
    version="1.0.0",
)

# CORS middleware for Flutter frontend
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # In production, specify your Flutter app's origins
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(profiles.router, prefix=settings.API_V1_STR, tags=["profiles"])
app.include_router(routes.router, prefix=settings.API_V1_STR, tags=["routes"])
app.include_router(guides.router, prefix=settings.API_V1_STR, tags=["guides"])

