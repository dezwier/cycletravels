"""Cycle Travels' settings an admin changes without a deploy (learnfromdata shared/config/SPEC.md),
on the shared admin's Config page. The minimum app version defaults to MIN_APP_VERSION."""

from lfd_config import Config, config_tables, min_app_version

from app.core.config import settings
from app.db.session import Base, engine

# On the models' metadata too, so Alembic knows the tables.
LfdConfig, LfdConfigHistory = config_tables(Base.metadata)

config = Config(engine, [min_app_version(default=lambda: settings.MIN_APP_VERSION.strip())])
