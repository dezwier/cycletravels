from datetime import datetime, timedelta
from types import SimpleNamespace
from uuid import uuid4

from app.services.providers.base import ActivityPage, ListedActivity
from app.services.sync_runner import _discover


class _Db:
    def add(self, row):
        return None

    def commit(self):
        return None

    def refresh(self, row):
        return None


class _Provider:
    def __init__(self, pages):
        self.pages = list(pages)
        self.calls = []

    def list_activities(self, token, cursor):
        self.calls.append(cursor)
        if not self.pages:
            return ActivityPage(activities=[], done=True)
        return self.pages.pop(0)


def _listed(external_id, started, known=False):
    return ListedActivity(
        external_id=external_id,
        name="Ride",
        sport_type="Ride",
        started_at=started,
        duration_s=1000,
        distance_m=10000,
        elevation_m=10,
        is_cycling=True,
    )


def test_delta_discover_stops_on_known_page():
    now = datetime(2026, 9, 21, 8, 0)
    older = now - timedelta(days=2)
    pages = [
        ActivityPage(activities=[_listed("new", now), _listed("old", older)], next_cursor={"n": 2}, done=False),
        ActivityPage(activities=[_listed("old", older), _listed("older", older - timedelta(days=1))], done=True),
    ]
    provider = _Provider(pages)
    job = SimpleNamespace(
        cursor={},
        skipped_non_cycling_count=0,
        skipped_duplicate_count=0,
        discovered_count=0,
        message=None,
        updated_at=None,
        mode="delta",
        provider="strava",
        cancel_requested=False,
        status="running",
        rate_limited_until=None,
        error_message=None,
        imported_count=0,
        finished_at=None,
    )
    account = SimpleNamespace(
        cursor={"newest_external_id": "old", "newest_started_at": older.isoformat(), "backfill_complete": True},
        last_synced_at=older,
        access_token_encrypted="x",
        token_expires_at=now + timedelta(hours=1),
        refresh_token_encrypted=None,
    )
    job.profile_id = uuid4()

    def fake_token(*args, **kwargs):
        return "token"

    import app.services.sync_runner as runner

    original = runner._fresh_access_token
    runner._fresh_access_token = fake_token
    original_stop = runner._should_stop
    runner._should_stop = lambda db, job: False
    try:
        _discover(
            _Db(),
            job,
            account,
            provider,
            {},
            {"old", "older"},
            mode="delta",
        )
    finally:
        runner._fresh_access_token = original
        runner._should_stop = original_stop

    ids = [item["external_id"] for item in job.cursor["ids"]]
    assert ids == ["new"]
    assert job.cursor["phase"] == "import"
    assert len(provider.calls) == 2
