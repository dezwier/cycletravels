"""POST /auth/firebase: the shared lfd-account router with Cycle Travels profiles.

The sign-in rules themselves are tested in learnfromdata shared/account.
"""

import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

from datetime import date

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from lfd_account import Claims, InvalidToken
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.api.v1 import auth
from app.core.dependencies import get_db
from app.db.base import *  # noqa: F401,F403
from app.db.session import Base
from app.models.profile import Profile

TOKENS = {
    "new": Claims(uid="u1", email="new@x.com", email_verified=True, name="New Rider"),
    "taken": Claims(uid="u2", email="taken@x.com", email_verified=True),
}


@pytest.fixture
def setup(monkeypatch):
    def verify(token):
        if token not in TOKENS:
            raise InvalidToken("Invalid Firebase token")
        return TOKENS[token]

    monkeypatch.setattr("lfd_account.firebase.verify_id_token", verify)
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    Base.metadata.create_all(engine, tables=[Base.metadata.tables["profiles"]])
    db = sessionmaker(bind=engine)()
    app = FastAPI()
    app.include_router(auth.router, prefix="/api/v1")
    app.dependency_overrides[get_db] = lambda: db
    yield TestClient(app), db
    db.close()


def test_new_uid_creates_profile(setup):
    client, db = setup
    response = client.post("/api/v1/auth/firebase", json={"id_token": "new"})
    assert response.status_code == 200
    body = response.json()
    assert body["access_token"]
    assert body["profile"]["email"] == "new@x.com"
    profile = db.query(Profile).one()
    assert (profile.firebase_uid, profile.user, profile.full_name) == ("u1", "new", "New Rider")


def test_bad_token_is_401(setup):
    client, _ = setup
    assert client.post("/api/v1/auth/firebase", json={"id_token": "nope"}).status_code == 401


def test_email_of_another_firebase_user_is_409(setup):
    client, db = setup
    db.add(Profile(email="taken@x.com", user="taken", joined_since=date.today(), firebase_uid="u9"))
    db.commit()
    response = client.post("/api/v1/auth/firebase", json={"id_token": "taken"})
    assert response.status_code == 409
    assert response.json()["detail"]["code"] == "email_in_use"
