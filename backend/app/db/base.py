from app.core.admin_config import LfdConfig, LfdConfigHistory  # noqa: F401  the shared settings' tables
from app.core.analytics import LfdEvents  # noqa: F401  the shared analytics' table
from app.crons import scheduler as _scheduler  # noqa: F401  lfd_job_runs, lfd_cron_settings
from app.db.session import Base
from app.models.activity_media import ActivityMedia
from app.models.connected_account import ConnectedAccount
from app.models.forum import Forum
from app.models.guide import Guide
from app.models.guide_profile import GuideProfile
from app.models.message import Message
from app.models.profile import Profile

# Import all models so Alembic can detect them
from app.models.route import Route
from app.models.route_profile import RouteProfile
from app.models.story import Story
from app.models.story_profile import StoryProfile
from app.models.topic import Topic
from app.models.user_activity import UserActivity
from app.services.job_queue import LfdJobs  # noqa: E402,F401  the shared job queue's table
