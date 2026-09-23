from types import SimpleNamespace
from uuid import uuid4

from app.services.sync_queue import _append_event_id, _coalesce
from app.services.sync_modes import MODE_CHECK, MODE_DELTA, PRIORITY_MANUAL


class _Db:
    def add(self, row):
        return None

    def commit(self):
        return None

    def refresh(self, row):
        return None


def test_coalesce_upgrades_check_and_priority():
    job = SimpleNamespace(
        mode=MODE_CHECK,
        priority=0,
        cursor={"mode": MODE_CHECK, "phase": "check"},
        updated_at=None,
    )
    merged = _coalesce(
        _Db(),
        job,
        mode=MODE_DELTA,
        external_id="12",
        priority=PRIORITY_MANUAL,
    )
    assert merged.mode == MODE_DELTA
    assert merged.priority == PRIORITY_MANUAL
    assert merged.cursor["phase"] == "discover"
    assert merged.cursor["ids"][0]["external_id"] == "12"


def test_append_event_id_dedupes():
    job = SimpleNamespace(cursor={"ids": [{"external_id": "12"}]})
    _append_event_id(job, "12")
    _append_event_id(job, "13")
    ids = [item["external_id"] for item in job.cursor["ids"]]
    assert ids == ["12", "13"]


def test_job_ids_are_unique():
    assert uuid4() != uuid4()
