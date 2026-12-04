"""POST /auth/firebase rules from learnfromdata shared/account/SPEC.md."""

import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

from datetime import date
from unittest.mock import patch

import pytest
from fastapi import HTTPException
from lfd_account import Claims, InvalidToken
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.api.v1 import auth
from app.db.base import *  # noqa: F401,F403
from app.db.session import Base
from app.models.profile import Profile


@pytest.fixture
def db():
    engine = create_engine("sqlite://")
    Base.metadata.create_all(engine, tables=[Base.metadata.tables["profiles"]])
    session = sessionmaker(bind=engine)()
    yield session
    session.close()


def _profile(db, email, uid=None):
    profile = Profile(email=email, user=email.split("@")[0], joined_since=date.today(), firebase_uid=uid)
    db.add(profile)
    db.commit()
    return profile


def _claims(uid, email, verified=True, **extra):
    return Claims(uid=uid, email=email, email_verified=verified, **extra)


def test_new_uid_creates_profile(db):
    profile = auth.sign_in(db, _claims("u1", "new@x.com", name="New Rider"))
    assert profile.firebase_uid == "u1"
    assert profile.email == "new@x.com"
    assert profile.user == "new"
    assert profile.full_name == "New Rider"


def test_known_uid_returns_same_profile(db):
    existing = _profile(db, "me@x.com", uid="u1")
    assert auth.sign_in(db, _claims("u1", "me@x.com")).id == existing.id


def test_verified_email_claims_profile_from_before_firebase(db):
    old = _profile(db, "old@x.com")
    profile = auth.sign_in(db, _claims("u2", "OLD@x.com".lower()))
    assert profile.id == old.id
    assert profile.firebase_uid == "u2"


def test_unverified_email_cannot_claim_old_profile(db):
    _profile(db, "old@x.com")
    with pytest.raises(HTTPException) as err:
        auth.sign_in(db, _claims("u2", "old@x.com", verified=False))
    assert err.value.status_code == 409
    assert err.value.detail["code"] == "email_in_use"


def test_email_of_another_firebase_user_is_in_use(db):
    _profile(db, "taken@x.com", uid="u1")
    with pytest.raises(HTTPException) as err:
        auth.sign_in(db, _claims("u2", "taken@x.com"))
    assert err.value.status_code == 409


def test_verified_email_change_is_synced(db):
    _profile(db, "before@x.com", uid="u1")
    assert auth.sign_in(db, _claims("u1", "after@x.com")).email == "after@x.com"


def test_unverified_or_taken_email_is_not_synced(db):
    _profile(db, "other@x.com", uid="u9")
    _profile(db, "before@x.com", uid="u1")
    assert auth.sign_in(db, _claims("u1", "new@x.com", verified=False)).email == "before@x.com"
    assert auth.sign_in(db, _claims("u1", "other@x.com")).email == "before@x.com"


def test_endpoint_rejects_bad_token(db):
    with patch.object(auth, "verify_id_token", side_effect=InvalidToken("Invalid Firebase token")):
        with pytest.raises(HTTPException) as err:
            auth.login_firebase(auth.FirebaseLogin(id_token="x"), db=db)
    assert err.value.status_code == 401


def test_endpoint_returns_session(db):
    with patch.object(auth, "verify_id_token", return_value=_claims("u1", "a@x.com")):
        response = auth.login_firebase(auth.FirebaseLogin(id_token="x"), db=db)
    assert response.access_token
    assert response.profile.email == "a@x.com"
