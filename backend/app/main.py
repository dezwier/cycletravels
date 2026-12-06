import logging
from contextlib import asynccontextmanager

import lfd_errors
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.v1 import (
    account,
    activities,
    app_config,
    auth,
    forums,
    guides,
    images,
    integrations,
    profiles,
    route_builder,
    routes,
    stories,
    webhooks,
)
from app.core.config import settings
from app.startup import init_db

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
    from app.services.media import start_background_sync

    start_background_sync()


    yield
    # Cleanup if needed (nothing for now)


lfd_errors.init(settings.SENTRY_DSN, app="cycletravels-api")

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

@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


app.include_router(auth.router, prefix=settings.API_V1_STR)
app.include_router(account.router, prefix=settings.API_V1_STR)
app.include_router(app_config.router, prefix=settings.API_V1_STR)
app.include_router(profiles.router, prefix=settings.API_V1_STR, tags=["profiles"])
app.include_router(route_builder.router, prefix=settings.API_V1_STR, tags=["routes"])
app.include_router(routes.router, prefix=settings.API_V1_STR, tags=["routes"])
app.include_router(guides.router, prefix=settings.API_V1_STR, tags=["guides"])
app.include_router(stories.router, prefix=settings.API_V1_STR, tags=["stories"])
app.include_router(images.router, prefix=settings.API_V1_STR, tags=["images"])
app.include_router(forums.router, prefix=settings.API_V1_STR, tags=["forums"])
app.include_router(integrations.router, prefix=settings.API_V1_STR, tags=["integrations"])
app.include_router(activities.router, prefix=settings.API_V1_STR, tags=["activities"])
app.include_router(webhooks.router, prefix=settings.API_V1_STR, tags=["webhooks"])

