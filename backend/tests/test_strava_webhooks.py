from types import SimpleNamespace
from uuid import uuid4

from fastapi import HTTPException
import pytest

from app.api.v1 import webhooks
from app.services.sync_modes import MODE_EVENT, PRIORITY_EVENT
from app.services.webhook_inbox import process_event


class _Query:
    def __init__(self, rows):
        self.rows = rows

    def filter(self, *args, **kwargs):
        return self

    def first(self):
        return self.rows[0] if self.rows else None


class _Db:
    def __init__(self, account=None):
        self.account = account
        self.enqueued = []
        self.deleted = []
        self.committed = False

    def query(self, model):
        if self.account is not None:
            return _Query([self.account])
        return _Query([])

    def delete(self, row):
        self.deleted.append(row)

    def add(self, row):
        return None

    def commit(self):
        self.committed = True


def test_webhook_challenge_rejects_bad_token(monkeypatch):
    monkeypatch.setattr(webhooks.settings, "STRAVA_WEBHOOK_VERIFY_TOKEN", "secret")
    monkeypatch.setattr(webhooks.settings, "SECRET_KEY", "other")
    with pytest.raises(HTTPException) as raised:
        webhooks.strava_webhook_challenge(
            hub_mode="subscribe",
            hub_challenge="abc",
            hub_verify_token="nope",
        )
    assert raised.value.status_code == 403


def test_webhook_challenge_returns_challenge(monkeypatch):
    monkeypatch.setattr(webhooks.settings, "STRAVA_WEBHOOK_VERIFY_TOKEN", "secret")
    body = webhooks.strava_webhook_challenge(
        hub_mode="subscribe",
        hub_challenge="abc",
        hub_verify_token="secret",
    )
    assert body == {"hub.challenge": "abc"}


def test_process_create_enqueues_event(monkeypatch):
    account = SimpleNamespace(profile_id=uuid4(), provider="strava", external_user_id="9")
    db = _Db(account)
    captured = {}

    def fake_enqueue(db, profile_id, provider, **kwargs):
        captured.update(kwargs)
        captured["profile_id"] = profile_id
        captured["provider"] = provider
        return SimpleNamespace()

    monkeypatch.setattr("app.services.webhook_inbox.enqueue_sync", fake_enqueue)
    event = SimpleNamespace(
        provider="strava",
        external_user_id="9",
        object_type="activity",
        object_id="55",
        aspect_type="create",
        payload={},
        status="pending",
        processed_at=None,
        error_message=None,
    )
    process_event(db, event)
    assert captured["mode"] == MODE_EVENT
    assert captured["external_id"] == "55"
    assert captured["priority"] == PRIORITY_EVENT
    assert event.status == "processed"


def test_process_delete_unlinks(monkeypatch):
    account = SimpleNamespace(profile_id=uuid4(), provider="strava", external_user_id="9")
    db = _Db(account)
    called = {}

    def fake_unlink(db, profile_id, provider, external_id):
        called["external_id"] = external_id
        return True

    monkeypatch.setattr("app.services.webhook_inbox.unlink_provider_activity", fake_unlink)
    event = SimpleNamespace(
        provider="strava",
        external_user_id="9",
        object_type="activity",
        object_id="55",
        aspect_type="delete",
        payload={},
        status="pending",
        processed_at=None,
        error_message=None,
    )
    process_event(db, event)
    assert called["external_id"] == "55"
    assert event.status == "processed"


def test_athlete_revoke_disconnects(monkeypatch):
    account = SimpleNamespace(profile_id=uuid4(), provider="strava", external_user_id="9")
    db = _Db(account)
    event = SimpleNamespace(
        provider="strava",
        external_user_id="9",
        object_type="athlete",
        object_id="9",
        aspect_type="update",
        payload={"updates": {"authorized": "false"}},
        status="pending",
        processed_at=None,
        error_message=None,
    )
    process_event(db, event)
    assert db.deleted == [account]
    assert event.status == "processed"
