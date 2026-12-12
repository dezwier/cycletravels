"""learnfromdata.ai's Ride Map signs riders in through the site's gateway: only with its key,
only for a signed-in email, and a new email gets a profile the phone app can claim later."""
import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")
from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from fastapi import HTTPException

from app.api.v1 import site
from app.core.config import settings
from app.services import site_session


@pytest.fixture(autouse=True)
def key(monkeypatch):
    monkeypatch.setattr(settings, "SITE_GATEWAY_KEY", "k" * 32)


def test_no_key_on_the_api_refuses_everyone(monkeypatch):
    monkeypatch.setattr(settings, "SITE_GATEWAY_KEY", "")
    assert not site_session.gateway_allows("")
    assert not site_session.gateway_allows(None)


def test_a_wrong_key_is_a_403():
    with pytest.raises(HTTPException) as err:
        site.site_session(x_site_gateway_key="nope", x_user_email="a@b.c", db=MagicMock())
    assert err.value.status_code == 403


@pytest.mark.parametrize("email", [None, "", "  ", "not-an-email"])
def test_signed_out_is_a_401(email):
    with pytest.raises(HTTPException) as err:
        site.site_session(x_site_gateway_key="k" * 32, x_user_email=email, db=MagicMock())
    assert err.value.status_code == 401


def test_an_existing_rider_is_found_by_email(monkeypatch):
    rider = SimpleNamespace(id=uuid4())
    db = MagicMock()
    db.query.return_value.filter.return_value.one_or_none.return_value = rider
    assert site_session.site_rider(db, "rider@example.com") is rider
    db.add.assert_not_called()


def test_a_new_email_gets_a_profile_without_a_firebase_uid(monkeypatch):
    monkeypatch.setattr(site_session.analytics, "track", lambda *a, **k: None)
    db = MagicMock()
    db.query.return_value.filter.return_value.one_or_none.return_value = None
    profile = site_session.site_rider(db, "new.rider@example.com")
    db.add.assert_called_once_with(profile)
    assert profile.email == "new.rider@example.com"
    assert profile.user == "new.rider"
    assert profile.firebase_uid is None


def test_email_is_trimmed_and_lowercased():
    assert site_session.normalized_email("  Rider@Example.COM ") == "rider@example.com"
