"""GET /config/app-version (learnfromdata shared/app_update/SPEC.md)."""

import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

from app.api.v1 import app_config
from app.core.admin_config import config
from app.core.config import settings


def _no_overrides(monkeypatch):
    monkeypatch.setattr(config, "_overrides", lambda: {})


def test_blocks_nothing_by_default(monkeypatch):
    _no_overrides(monkeypatch)
    monkeypatch.setattr(settings, "MIN_APP_VERSION", "")
    assert app_config.app_version() == {"min_app_version": ""}


def test_serves_the_env_value(monkeypatch):
    _no_overrides(monkeypatch)
    monkeypatch.setattr(settings, "MIN_APP_VERSION", " 1.2.0 ")
    assert app_config.app_version() == {"min_app_version": "1.2.0"}
