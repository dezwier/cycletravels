"""The shared admin pages, Users, Ops, Config and Analytics (learnfromdata shared/admin/SPEC.md), for Cycle Travels.

Mounted at /api/v1/admin/lfd. Only the admin gateway (private.learnfromdata.ai) gets in, with
ADMIN_GATEWAY_KEY. Riders are profiles: UUID ids, joined on `joined_since`, and no admin flag, so
Users has no Admin column. Ops shows the activity job queue and the scheduled jobs of
app/crons/crons.yaml (run by the activity-sync worker), editable there.
"""

from uuid import UUID

from lfd_admin import AdminApp, admin_router
from sqlalchemy.orm import Session

from app.core.admin_config import config
from app.core.analytics import analytics
from app.core.config import settings
from app.core.dependencies import get_db
from app.crons.scheduler import cron_settings, jobs, runs, yaml_jobs
from app.models.profile import Profile
from app.services import job_queue
from app.services.account import delete_account


def _delete_profile(db: Session, profile_id: UUID) -> None:
    """As DELETE /account: Firebase first, then every row and file; it commits."""
    profile = db.get(Profile, profile_id)
    if profile is not None:
        delete_account(db, profile)


def _columns(_db: Session, profiles: list[Profile]) -> dict:
    return {
        p.id: {"User": p.user, "Trips": p.trips_done, "Km": round(p.km_ridden or 0), "Countries": p.countries_done}
        for p in profiles
    }


router = admin_router(
    AdminApp(
        session=get_db,
        user_model=Profile,
        name_fields=("full_name", "user"),
        delete_user=_delete_profile,
        gateway_key=lambda: settings.ADMIN_GATEWAY_KEY,
        gateway_user_email=lambda: settings.ADMIN_GATEWAY_USER_EMAIL,
        created_field="joined_since",
        admin_field=None,
        user_columns=_columns,
        jobs=job_queue.queue,
        scheduled=jobs,
        runs=runs,
        cron_defaults=yaml_jobs,
        cron_settings=cron_settings,
        config=config,
        analytics=analytics,
    )
)
