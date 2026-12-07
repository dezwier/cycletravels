"""Force update (learnfromdata shared/app_update/SPEC.md)."""

from fastapi import APIRouter

from app.core.admin_config import config

router = APIRouter(prefix="/config", tags=["config"])


@router.get("/app-version")
def app_version() -> dict[str, str]:
    """The oldest app version that may run: the admin's setting, else MIN_APP_VERSION."""
    return {"min_app_version": config.get("min_app_version")}
