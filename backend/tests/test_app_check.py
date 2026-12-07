"""App Check on the API (learnfromdata shared/app_check/SPEC.md): with enforcement on, the
enforced paths answer 403 app_check_failed without a valid token."""

import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

from fastapi.testclient import TestClient
from lfd_app_check import AppCheck

from app.main import app


def _enforcing_client() -> TestClient:
    options = next(m.kwargs for m in app.user_middleware if m.cls is AppCheck)

    def verify(token: str) -> dict:
        if token != "good":
            raise ValueError("bad token")
        return {}

    return TestClient(AppCheck(app, **{**options, "enforce_now": True, "verify": verify}))


def test_an_enforced_path_needs_a_valid_token():
    client = _enforcing_client()
    for headers in ({}, {"X-Firebase-AppCheck": "forged"}):
        response = client.post("/api/v1/routes/preview", json={"points": []}, headers=headers)
        assert response.status_code == 403
        assert response.json()["code"] == "app_check_failed"


def test_other_paths_are_only_counted():
    assert _enforcing_client().get("/health").status_code == 200
