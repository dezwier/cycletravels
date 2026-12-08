"""POST /analytics/events: the phone's usage events (shared lfd-analytics)."""

from lfd_analytics import events_router

from app.core.analytics import analytics
from app.core.dependencies import get_current_profile_id_optional

router = events_router(analytics, user_id=get_current_profile_id_optional)
