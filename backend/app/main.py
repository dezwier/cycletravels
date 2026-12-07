import logging
from contextlib import asynccontextmanager

import lfd_errors
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from lfd_api import RateLimit, Rule, bearer_user

from app.api.v1 import (
    account,
    activities,
    admin_lfd,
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
from app.core.security import decode_token

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Start background work. The schema is Alembic's (railway.json preDeployCommand)."""
    logger.info("Starting Cycle Travels Backend...")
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

# Request limits per caller (learnfromdata shared/api/SPEC.md); inside CORS so a 429 keeps its headers.
app.add_middleware(
    RateLimit,
    default=Rule("", 300, 60),
    rules=[
        Rule("/api/v1/webhooks", None),  # Strava's servers, one request per event
        Rule("/api/v1/activities/ingest", None),  # a phone sends its whole health history, one workout each
        Rule("/api/v1/images/files", 1200),  # galleries: one request per photo
        Rule("/api/v1/activities/media/files", 1200),
        Rule("/api/v1/images/proxy", 120),  # fetches other sites' images
    ],
    key=bearer_user(decode_token),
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
app.include_router(admin_lfd.router, prefix=f"{settings.API_V1_STR}/admin/lfd", tags=["admin"])

