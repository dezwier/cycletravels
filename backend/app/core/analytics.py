"""Analytics on the shared lfd-analytics: events in `lfd_events`, in Cycle Travels' Postgres.

The phone sends its events to POST /api/v1/analytics/events; the API records the steps that land
here (`analytics.track`); the admin's Analytics page reads the figures. Riders are profiles, so
`who` is the profile's UUID. See learnfromdata shared/analytics/SPEC.md.
"""

from lfd_analytics import Analytics, analytics_tables

from app.db.session import Base, engine

# On the models' metadata too, so Alembic and tests' create_all know the table.
LfdEvents = analytics_tables(Base.metadata)

analytics = Analytics(engine)
