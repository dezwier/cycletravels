import logging
from contextlib import asynccontextmanager

import lfd_errors
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from lfd_api import RateLimit, Rule, bearer_user
from lfd_app_check import AppCheck

from app.api.v1 import (
    account,
    activities,
    admin_lfd,
    analytics_events,
    app_config,
    auth,
    example,
    guides,
    images,
    integrations,
    profiles,
    route_builder,
    routes,
    site,
    stories,
    webhooks,
)
from app.core.config import settings
from app.core.security import decode_token

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Start background work. The schema is Alembic's (the api's preDeploy in .railway/railway.ts)."""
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
        Rule("/api/v1/analytics/events", 60),  # batches of usage events from the phone
    ],
    key=bearer_user(decode_token),
)
# App Check (learnfromdata shared/app_check/SPEC.md): every request counted, hourly in the log;
# with APP_CHECK_ENFORCE=1 the `enforce` paths need a token from the genuine app. Inside CORS.
app.add_middleware(
    AppCheck,
    enforce=[
        "/api/v1/images/upload",  # photo uploads, stored for good
        "/api/v1/activities/upload",  # GPX uploads, parsed and stored
        "/api/v1/routes/upload",
        "/api/v1/routes/preview",  # GraphHopper, paid per request
    ],
    exempt=[
        "/api/v1/webhooks",  # Strava's servers
        "/api/v1/integrations/strava/callback",  # OAuth redirects, in the browser
        "/api/v1/integrations/komoot/callback",
        "/api/v1/admin/lfd",  # the admin gateway, with its own key
        "/api/v1/images/files",  # image and video loads, not all through the API client
        "/api/v1/activities/media/files",
    ],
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
app.include_router(integrations.router, prefix=settings.API_V1_STR, tags=["integrations"])
app.include_router(activities.router, prefix=settings.API_V1_STR, tags=["activities"])
app.include_router(example.router, prefix=settings.API_V1_STR)
app.include_router(site.router, prefix=settings.API_V1_STR)
app.include_router(webhooks.router, prefix=settings.API_V1_STR, tags=["webhooks"])
app.include_router(analytics_events.router, prefix=settings.API_V1_STR)
app.include_router(admin_lfd.router, prefix=f"{settings.API_V1_STR}/admin/lfd", tags=["admin"])

