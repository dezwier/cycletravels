"""The shared admin pages (lfd-admin) for riders: UUID ids, joined_since, no admin flag."""

import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

import importlib
from datetime import date, timedelta
from uuid import uuid4

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from lfd_analytics import Analytics
from lfd_jobs.runlog import SqlRunLog, runs_table
from lfd_jobs.settings import SqlCronSettings, cron_settings_table
from sqlalchemy import MetaData, create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.api.v1 import admin_lfd, analytics_events
from app.core import analytics as app_analytics
from app.core.config import settings
from app.core.dependencies import get_db
from app.crons import scheduler as crons
from app.models.profile import Profile

KEY = "gateway-test-key-0123456789"
BASE = "/api/v1/admin/lfd"


@pytest.fixture
def client(monkeypatch, jobs):  # jobs: tests/conftest.py, swaps app.services.job_queue.queue
    engine = create_engine("sqlite://", poolclass=StaticPool, connect_args={"check_same_thread": False})
    Profile.__table__.create(engine)
    make = sessionmaker(bind=engine)
    with make() as db:
        db.add_all([
            Profile(id=uuid4(), email="me@example.com", user="me", full_name="Me", joined_since=date.today() - timedelta(days=40)),
            Profile(id=uuid4(), email="ann@example.com", user="ann", full_name="Ann", joined_since=date.today(), km_ridden=1234.4),
        ])
        db.commit()

    def db_session():
        with make() as db:
            yield db

    monkeypatch.setattr(settings, "ADMIN_GATEWAY_KEY", KEY)
    monkeypatch.setattr(settings, "ADMIN_GATEWAY_USER_EMAIL", "me@example.com")
    events = Analytics(engine)
    events.create()
    monkeypatch.setattr(app_analytics, "analytics", events)
    runs_table(MetaData()).create(engine)
    cron_settings_table(MetaData()).create(engine)
    monkeypatch.setattr(crons, "runs", SqlRunLog(engine))
    monkeypatch.setattr(crons, "cron_settings", SqlCronSettings(engine))
    # The routers hold the queue and analytics they were built with: build them again on the test ones.
    router = importlib.reload(admin_lfd).router
    app = FastAPI()
    app.include_router(router, prefix=BASE)
    app.include_router(importlib.reload(analytics_events).router, prefix="/api/v1")
    app.dependency_overrides[get_db] = db_session
    return TestClient(app, headers={"X-Admin-Gateway-Key": KEY})


def test_only_the_gateway_gets_in(client: TestClient):
    assert client.get(f"{BASE}/users", headers={"X-Admin-Gateway-Key": "wrong"}).status_code == 401


def test_riders_newest_first_without_admin_flag(client: TestClient):
    body = client.get(f"{BASE}/users").json()
    assert body["total"] == 2 and body["has_admin"] is False
    ann, me = body["items"]
    assert (ann["name"], ann["columns"]["Km"], ann["created_at"][:10]) == ("Ann", 1234, date.today().isoformat())
    assert client.patch(f"{BASE}/users/{ann['id']}", json={"is_admin": True}).status_code == 400
    assert client.delete(f"{BASE}/users/{me['id']}").status_code == 400  # the gateway's own profile
    over = client.get(f"{BASE}/users/over-time", params={"days": 30}).json()
    assert over["before"] == 1 and over["buckets"][-1]["count"] == 1


def test_ops_shows_the_queue_and_the_scheduled_jobs(client: TestClient, jobs):
    jobs.enqueue("sync", {}, subject="profile:1:strava")
    body = client.get(f"{BASE}/ops").json()
    assert body["queue"] == {"sync": {"pending": 1}} and body["editable"] is True
    assert [j["id"] for j in body["scheduled"]] == ["analytics_prune"]


def test_analytics_events_reach_the_admin(client: TestClient):
    from app.core.security import create_access_token

    key = client.headers.pop("X-Admin-Gateway-Key")  # the phone has no gateway key
    before = client.post("/api/v1/analytics/events", json={"events": [{"name": "app_open"}], "install_id": "abc"})
    assert before.json() == {"saved": 1}
    rider = uuid4()
    signed_in = client.post(
        "/api/v1/analytics/events",
        json={"events": [{"name": "app_open"}]},
        headers={"Authorization": f"Bearer {create_access_token(rider)}"},
    )
    assert signed_in.json() == {"saved": 1}
    bad_token = client.post(
        "/api/v1/analytics/events",
        json={"events": [{"name": "app_open"}], "install_id": "abc"},
        headers={"Authorization": "Bearer nonsense"},
    )
    assert bad_token.json() == {"saved": 1}  # an install's event, not a 401
    bad = client.post("/api/v1/analytics/events", json={"events": [{"name": "Bad"}], "install_id": "abc"})
    assert bad.status_code == 422
    client.headers["X-Admin-Gateway-Key"] = key

    active = client.get(f"{BASE}/analytics/active", params={"days": 30})
    assert active.status_code == 200 and active.json()["dau"] >= 2
    top = client.get(f"{BASE}/analytics/events", params={"days": 7}).json()
    assert any(e["name"] == "app_open" for e in top["items"])
    assert app_analytics.analytics.forget(rider) == 1
