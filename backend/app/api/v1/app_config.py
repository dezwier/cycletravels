"""Force update (learnfromdata shared/app_update/SPEC.md)."""

from fastapi import APIRouter

from app.core.config import settings

router = APIRouter(prefix="/config", tags=["config"])


@router.get("/app-version")
def app_version() -> dict[str, str]:
    """The oldest app version that may run."""
    return {"min_app_version": settings.MIN_APP_VERSION.strip()}
