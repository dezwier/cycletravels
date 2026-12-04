import os

os.environ.setdefault(
    "SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test"
)
from types import SimpleNamespace
from unittest.mock import MagicMock, patch
from uuid import uuid4

import pytest
from fastapi import HTTPException

from app.api.v1 import profiles
from app.schemas.profile import ProfileUpdate


def test_cannot_read_someone_elses_profile():
    me = SimpleNamespace(id=uuid4())
    with pytest.raises(HTTPException) as err:
        profiles.get_profile_endpoint(uuid4(), current=me, db=MagicMock())
    assert err.value.status_code == 403


def test_cannot_update_someone_elses_profile():
    me = SimpleNamespace(id=uuid4())
    with pytest.raises(HTTPException) as err:
        profiles.update_profile_endpoint(
            uuid4(), ProfileUpdate(password="taken"), current=me, db=MagicMock()
        )
    assert err.value.status_code == 403


def test_update_own_profile_never_sets_password():
    me = SimpleNamespace(id=uuid4())
    with patch.object(profiles, "update_profile") as update:
        profiles.update_profile_endpoint(
            me.id, ProfileUpdate(password="new", bio="hi"), current=me, db=MagicMock()
        )
    sent = update.call_args.kwargs["profile_update"]
    assert sent.password is None
    assert sent.bio == "hi"


def test_check_email_endpoint_is_gone():
    paths = {route.path for route in profiles.router.routes}
    assert "/profiles/check-email/{email}" not in paths
