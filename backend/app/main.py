from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from contextlib import asynccontextmanager
from app.api.v1 import profiles, routes, guides, stories
from app.core.config import settings
from app.startup import init_db
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Initialize database tables on startup"""
    logger.info("Starting Cycle Travels Backend...")
    try:
        init_db()
    except Exception as e:
        logger.error(f"Startup error: {e}")
        # Don't crash - let the app start and show the error
    yield
    # Cleanup if needed (nothing for now)


app = FastAPI(
    title=settings.PROJECT_NAME,
    version="1.0.0",
    lifespan=lifespan,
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
app.include_router(stories.router, prefix=settings.API_V1_STR, tags=["stories"])

