from app.db.session import Base

# Import all models so Alembic can detect them
from app.models.route import Route
from app.models.profile import Profile
from app.models.route_profile import RouteProfile
from app.models.guide import Guide
from app.models.guide_profile import GuideProfile
from app.models.story import Story
from app.models.story_profile import StoryProfile
from app.models.forum import Forum
from app.models.topic import Topic
from app.models.message import Message

