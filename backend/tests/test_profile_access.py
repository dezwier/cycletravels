import os

os.environ.setdefault(
    "SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test"
)
from types import SimpleNamespace
from unittest.mock import MagicMock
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
            uuid4(), ProfileUpdate(bio="taken"), current=me, db=MagicMock()
        )
    assert err.value.status_code == 403


def test_password_and_email_are_not_profile_fields():
    assert "password" not in ProfileUpdate.model_fields
    assert "email" not in ProfileUpdate.model_fields


def test_password_endpoints_are_gone():
    paths = {(route.path, tuple(route.methods)) for route in profiles.router.routes}
    assert ("/profiles", ("POST",)) not in paths
    assert ("/profiles/login", ("POST",)) not in paths


def test_check_email_endpoint_is_gone():
    paths = {route.path for route in profiles.router.routes}
    assert "/profiles/check-email/{email}" not in paths
