from sqlalchemy import create_engine
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import NullPool

from app.core.config import settings

# No idle connections kept open on Postgres: each session opens one and closes it when done.
# Idle pooled connections send TCP keepalives to Postgres every minute or so, which Railway
# counts as outbound traffic, so the API never sleeps (sleepApplication) and pays for its
# memory around the clock. Opening a connection over the private network takes a few ms.
_url = settings.database_uri
engine = (
    create_engine(_url, poolclass=NullPool)
    if _url.startswith("postgresql")
    else create_engine(_url, pool_pre_ping=True)
)
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

Base = declarative_base()

