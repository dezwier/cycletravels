import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")
from types import SimpleNamespace
from unittest.mock import patch
from uuid import uuid4

import pytest
from fastapi import HTTPException
from fastapi.security import HTTPAuthorizationCredentials

from app.core import dependencies
from app.core.security import create_access_token


def _bearer(token):
    return HTTPAuthorizationCredentials(scheme="Bearer", credentials=token)


def test_oauth_state_is_not_accepted_as_a_session():
    """The OAuth state travels through the browser and Strava in URLs: it must not sign anyone in."""
    rider = uuid4()
    state = create_access_token(rider, extra={"purpose": "oauth", "provider": "strava"})
    with patch.object(dependencies, "get_profile", return_value=SimpleNamespace(id=rider)):
        with pytest.raises(HTTPException) as err:
            dependencies.get_current_profile(creds=_bearer(state), db=None)
        assert err.value.status_code == 401
        assert dependencies.get_current_profile_id_optional(creds=_bearer(state)) is None

        session = create_access_token(rider)
        assert dependencies.get_current_profile(creds=_bearer(session), db=None).id == rider
        assert dependencies.get_current_profile_id_optional(creds=_bearer(session)) == rider
