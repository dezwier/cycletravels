from datetime import datetime, timedelta
from types import SimpleNamespace
from uuid import uuid4

from app.services.sync_queue import job_to_dict, progress_message


def _job(**kwargs):
    now = datetime(2026, 9, 23, 8, 0)
    defaults = dict(
        id=uuid4(),
        provider="strava",
        status="running",
        mode="delta",
        message=None,
        cancel_requested=False,
        cursor={"mode": "delta", "phase": "import", "ids": [{"external_id": "1"}, {"external_id": "2"}], "index": 0},
        discovered_count=2,
        imported_count=0,
        skipped_duplicate_count=0,
        skipped_non_cycling_count=0,
        failed_count=0,
        rate_limited_until=None,
        error_message=None,
        created_at=now,
        updated_at=now,
        finished_at=None,
    )
    defaults.update(kwargs)
    return SimpleNamespace(**defaults)


def test_progress_message_importing():
    text = progress_message(_job())
    assert "Importing 1 of 2 from Strava" == text


def test_progress_message_checking():
    text = progress_message(_job(mode="check", cursor={"mode": "check", "phase": "check"}))
    assert text == "Checking Strava for new rides"


def test_progress_message_rate_limit():
    until = datetime.utcnow() + timedelta(minutes=10)
    job = _job(
        rate_limited_until=until,
        cursor={"rate_limit": {"kind": "short"}, "phase": "import"},
    )
    text = progress_message(job)
    assert "15-minute limit" in text


def test_job_to_dict_includes_mode_and_message():
    data = job_to_dict(_job(message="Importing 1 of 2 from Strava"))
    assert data["mode"] == "delta"
    assert data["message"] == "Importing 1 of 2 from Strava"
    assert data["remaining_count"] == 2
    assert data["phase"] == "import"


def test_completed_up_to_date():
    job = _job(
        status="completed",
        imported_count=0,
        finished_at=datetime.utcnow(),
        cursor={"mode": "check", "phase": "check"},
    )
    assert "Up to date" in progress_message(job)
