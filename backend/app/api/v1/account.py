"""Delete the rider's data or the whole account (shared/account/SPEC.md)."""

import logging

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.core.dependencies import get_current_profile, get_db
from app.models.profile import Profile
from app.services.account import delete_account, delete_profile_data

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/account", tags=["account"])


@router.delete("/data", status_code=status.HTTP_204_NO_CONTENT)
def delete_data_endpoint(
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    """Delete rides, photos, stories, routes, guides and messages; keep the account."""
    delete_profile_data(db, profile)


@router.delete("", status_code=status.HTTP_204_NO_CONTENT)
def delete_account_endpoint(
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db),
):
    """Delete the profile and all its data, then the Firebase user."""
    try:
        delete_account(db, profile)
    except Exception as exc:
        logger.exception("Deleting account %s failed", profile.id)
        raise HTTPException(status_code=502, detail="Could not delete the account. Try again.") from exc
