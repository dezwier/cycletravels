from datetime import datetime
from types import SimpleNamespace

from app.services.sync_runner import _newest_from_job


def test_newest_from_job_ignores_failed_queue_items():
    older = datetime(2026, 9, 20, 8, 0)
    failed_newer = datetime(2026, 9, 21, 8, 0)
    job = SimpleNamespace(
        cursor={
            "ids": [
                {
                    "external_id": "failed",
                    "started_at": failed_newer.isoformat(),
                    "synced": False,
                },
                {
                    "external_id": "ok",
                    "started_at": older.isoformat(),
                    "synced": True,
                },
            ]
        }
    )
    account = SimpleNamespace(
        cursor={
            "newest_external_id": "prior",
            "newest_started_at": datetime(2026, 9, 19, 8, 0).isoformat(),
        }
    )

    newest_id, newest_at = _newest_from_job(job, account)

    assert newest_id == "ok"
    assert newest_at == older


def test_newest_from_job_keeps_prior_watermark_when_all_fail():
    prior = datetime(2026, 9, 19, 8, 0)
    failed = datetime(2026, 9, 21, 8, 0)
    job = SimpleNamespace(
        cursor={
            "ids": [
                {
                    "external_id": "failed",
                    "started_at": failed.isoformat(),
                    "synced": False,
                }
            ]
        }
    )
    account = SimpleNamespace(
        cursor={"newest_external_id": "prior", "newest_started_at": prior.isoformat()}
    )

    newest_id, newest_at = _newest_from_job(job, account)

    assert newest_id == "prior"
    assert newest_at == prior
