from datetime import datetime, timedelta
from types import SimpleNamespace
from uuid import uuid4

from app.models.user_activity import UserActivity
from app.services.activity_import import import_ingest_activity, import_parsed_track
from app.services.duplicates import detect_duplicate, find_time_overlap_duplicate
from app.services.gpx_parse import TrackPoint, build_parsed_track


class _FakeStorage:
    def __init__(self):
        self.objects = {}

    def put(self, key, data):
        self.objects[key] = data

    def get(self, key):
        return self.objects.get(key)

    def delete(self, key):
        self.objects.pop(key, None)


class _MemDb:
    def __init__(self):
        self.rows: list[UserActivity] = []

    def add(self, row):
        if row not in self.rows:
            self.rows.append(row)

    def commit(self):
        return None

    def refresh(self, row):
        return None

    def query(self, model):
        return _Query(self, model)


class _Query:
    def __init__(self, db: _MemDb, model):
        self.db = db
        self.model = model
        self._filters = []

    def filter(self, *clauses):
        self._filters.extend(clauses)
        return self

    def first(self):
        return self._one(many=False)

    def all(self):
        return self._one(many=True)

    def _one(self, many):
        matches = list(self.db.rows)
        # The production filters are SQL expressions we cannot eval. Tests that
        # need query matching use detect_duplicate helpers with a real Session
        # mock below instead.
        return matches if many else (matches[0] if matches else None)


def _gps_track(*, start, hrs=None, powers=None, shift_m=0.0):
    points = []
    for i in range(5):
        points.append(
            TrackPoint(
                lat=51.0 + i * 0.001,
                lng=4.0 + shift_m + i * 0.001,
                ele=10 + i,
                time=start + timedelta(seconds=i * 60),
                hr=(hrs[i] if hrs else None),
                power=(powers[i] if powers else None),
            )
        )
    return build_parsed_track(points, name="Ride")


def test_time_overlap_matches_watch_ride_without_gps():
    start = datetime(2024, 6, 1, 8, 0)
    canonical = UserActivity(
        id=uuid4(),
        profile_id=uuid4(),
        provider="strava",
        external_id="s1",
        started_at=start,
        duration_s=3600,
        distance_m=40000,
        start_lat=51.0,
        start_lng=4.0,
        duplicate_of_id=None,
    )

    class _Q:
        def __init__(self, row):
            self.row = row

        def filter(self, *args, **kwargs):
            return self

        def all(self):
            return [self.row]

    db = SimpleNamespace(query=lambda *_a, **_k: _Q(canonical))
    match = find_time_overlap_duplicate(
        db,
        canonical.profile_id,
        started_at=start + timedelta(seconds=30),
        duration_s=3500,
        exclude_provider="apple_health",
    )
    assert match is canonical


def test_time_overlap_rejects_short_overlap():
    start = datetime(2024, 6, 1, 8, 0)
    canonical = UserActivity(
        id=uuid4(),
        profile_id=uuid4(),
        provider="strava",
        external_id="s1",
        started_at=start,
        duration_s=3600,
        duplicate_of_id=None,
    )

    class _Q:
        def filter(self, *args, **kwargs):
            return self

        def all(self):
            return [canonical]

    db = SimpleNamespace(query=lambda *_a, **_k: _Q())
    match = find_time_overlap_duplicate(
        db,
        uuid4(),
        started_at=start + timedelta(hours=3),
        duration_s=600,
        exclude_provider="apple_health",
    )
    assert match is None


def test_import_merges_hr_only_onto_gps_ride(monkeypatch):
    from app.services import activity_import as import_mod
    from app.services import activity_merge as merge_mod
    from app.services import duplicates as dup_mod

    storage = _FakeStorage()
    monkeypatch.setattr(import_mod, "get_gpx_storage", lambda: storage)
    monkeypatch.setattr(merge_mod, "get_gpx_storage", lambda: storage)
    monkeypatch.setattr(import_mod, "country_code_for", lambda *_a, **_k: "BE")
    monkeypatch.setattr(merge_mod, "country_code_for", lambda *_a, **_k: "BE")

    profile_id = uuid4()
    start = datetime(2024, 6, 1, 8, 0)
    gps = _gps_track(start=start)
    hr_points = [
        TrackPoint(time=start + timedelta(seconds=i * 60), hr=140 + i)
        for i in range(5)
    ]
    hr_only = build_parsed_track(hr_points, name="Watch")

    rows: list[UserActivity] = []

    class Session:
        def add(self, row):
            if row not in rows:
                rows.append(row)

        def commit(self):
            return None

        def refresh(self, row):
            return None

        def query(self, model):
            return Query()

    class Query:
        def __init__(self):
            self._external = None
            self._provider = None
            self._digest = None
            self._canonical_only = False
            self._id = None

        def filter(self, *clauses):
            text = " ".join(str(c) for c in clauses)
            if "external_id" in text:
                self._external = True
            if "content_hash" in text:
                self._digest = True
            if "duplicate_of_id" in text:
                self._canonical_only = True
            return self

        def first(self):
            if self._id:
                return next((r for r in rows if r.id == self._id), None)
            if self._external:
                return None
            if self._digest:
                return None
            return None

        def all(self):
            return [r for r in rows if r.duplicate_of_id is None]

    db = Session()

    def fake_detect(*_a, **kwargs):
        if not rows:
            return None
        from app.services.duplicates import DuplicateMatch

        return DuplicateMatch(rows[0], "time_overlap")

    monkeypatch.setattr(import_mod, "detect_duplicate", fake_detect)

    first = import_parsed_track(
        db,
        profile_id=profile_id,
        provider="strava",
        external_id="s1",
        parsed=gps,
        gpx_bytes=b"<gpx/>",
        name="Strava",
        sport_type="Ride",
        started_at=start,
        duration_s=240,
        distance_m=gps.distance_m,
        elevation_m=gps.elevation_m,
    )
    assert first.status == "imported"
    assert first.activity.geometry_simplified
    assert not first.activity.hr_profile

    second = import_parsed_track(
        db,
        profile_id=profile_id,
        provider="apple_health",
        external_id="hk:1",
        parsed=hr_only,
        gpx_bytes=None,
        name="Watch",
        sport_type="Ride",
        started_at=start,
        duration_s=240,
        distance_m=None,
        elevation_m=None,
    )
    assert second.status == "enriched"
    assert second.activity.id == first.activity.id
    assert second.activity.hr_profile
    assert second.activity.hr_profile[0]["bpm"] == 140
    assert second.activity.geometry_simplified
    sources = second.activity.source_contributions
    assert "strava" in sources
    assert "apple_health" in sources
    assert "hr" in sources["apple_health"]["fields"]


def test_ingest_payload_builds_sensor_points():
    payload = SimpleNamespace(
        external_id="hk:2",
        name="Indoor",
        sport_type="Ride",
        started_at=datetime(2024, 6, 1, 8, 0),
        duration_s=120,
        distance_m=0,
        elevation_m=None,
        points=[],
        hr_samples=[
            SimpleNamespace(t=datetime(2024, 6, 1, 8, 0), value=130),
            SimpleNamespace(t=datetime(2024, 6, 1, 8, 1), value=140),
            SimpleNamespace(t=datetime(2024, 6, 1, 8, 2), value=150),
        ],
        power_samples=[
            SimpleNamespace(t=datetime(2024, 6, 1, 8, 0), value=180),
            SimpleNamespace(t=datetime(2024, 6, 1, 8, 1), value=200),
            SimpleNamespace(t=datetime(2024, 6, 1, 8, 2), value=190),
        ],
    )
    from app.services.activity_import import _points_from_ingest

    points = _points_from_ingest(payload)
    assert len(points) == 3
    assert points[1].hr == 140
    assert points[2].power == 190
