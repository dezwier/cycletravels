"""DELETE /account removes every app row and file, then the Firebase user (lfd-account SPEC)."""

import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

from types import SimpleNamespace
from unittest.mock import MagicMock, patch
from uuid import uuid4

import pytest
from fastapi import HTTPException

from app.api.v1 import account as account_api
from app.services import account


def test_a_failing_row_deletion_keeps_the_firebase_user():
    """The rider can sign in and try again: nothing was deleted."""
    profile = SimpleNamespace(id=uuid4(), firebase_uid="u1", image_url=None)
    db = MagicMock()
    with patch.object(account, "delete_user_after_rows") as firebase, patch.object(
        account, "delete_profile_data", side_effect=RuntimeError("database down")
    ):
        with pytest.raises(HTTPException) as err:
            account_api.delete_account_endpoint(profile=profile, db=db)
    assert err.value.status_code == 502
    firebase.assert_not_called()
    db.commit.assert_not_called()


def test_account_delete_order():
    calls = []
    profile = SimpleNamespace(id=uuid4(), firebase_uid="u1", image_url="/api/v1/images/files/me.jpg")
    db = MagicMock()
    db.delete.side_effect = lambda row: calls.append("profile")
    db.commit.side_effect = lambda: calls.append("commit")
    with patch.object(
        account, "delete_user_after_rows", side_effect=lambda uid: calls.append(f"firebase:{uid}")
    ), patch.object(account, "delete_profile_data", side_effect=lambda *_: calls.append("data")), patch.object(
        account, "_remove_files"
    ) as remove, patch.object(account.analytics, "forget", side_effect=lambda who: calls.append(f"analytics:{who}")):
        account.delete_account(db, profile)
    assert calls == ["data", "profile", "commit", f"analytics:{profile.id}", "firebase:u1"]
    assert remove.call_args.args[0][0] == "uploads/me.jpg"


def test_only_our_upload_urls_map_to_files():
    assert account._image_file("/api/v1/images/files/a.png") == "uploads/a.png"
    assert account._image_file("https://lh3.googleusercontent.com/a.png") is None
    assert account._image_file("/api/v1/images/files/../x") is None
