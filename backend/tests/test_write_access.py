"""Every change goes through the signed-in rider: stories, routes, guides and image uploads need
a token, and only an item's owner may change or delete it, or read it: riders never see each
other's stories, routes or guides, and there is no forum."""
import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")
from datetime import datetime
from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from fastapi import HTTPException
from fastapi.dependencies.models import Dependant

from app.api.v1 import guides, routes, stories
from app.core.dependencies import get_current_profile
from app.core.ownership import require_owner
from app.main import app

# Writes that are not a rider's: Strava's webhook, sign-in (the app's and learnfromdata.ai's, by
# its gateway key), the admin gateway, and the phone's usage events (welcome before sign-in).
_OPEN = ("/api/v1/webhooks", "/api/v1/auth/", "/api/v1/site/session", "/api/v1/admin/lfd", "/api/v1/analytics/events")


def _calls(dependant: Dependant) -> set:
    found = {dependant.call}
    for sub in dependant.dependencies:
        found |= _calls(sub)
    return found


def test_every_write_needs_a_signed_in_rider():
    open_writes = [
        f"{method} {route.path}"
        for route in app.routes
        if getattr(route, "dependant", None) is not None
        for method in route.methods - {"GET", "HEAD", "OPTIONS"}
        if not route.path.startswith(_OPEN) and get_current_profile not in _calls(route.dependant)
    ]
    assert open_writes == []


def _db(owners):
    db = MagicMock()
    db.query.return_value.filter.return_value.all.return_value = [SimpleNamespace(profile_id=o) for o in owners]
    return db


def test_the_owner_may_change_it():
    me = SimpleNamespace(id=uuid4())
    require_owner(_db([me.id]), "story", uuid4(), me)


def test_someone_elses_item_is_a_403():
    me = SimpleNamespace(id=uuid4())
    with pytest.raises(HTTPException) as err:
        require_owner(_db([uuid4()]), "route", uuid4(), me)
    assert err.value.status_code == 403


def test_nobodys_item_is_a_404():
    with pytest.raises(HTTPException) as err:
        require_owner(_db([]), "guide", uuid4(), SimpleNamespace(id=uuid4()))
    assert err.value.status_code == 404


@pytest.mark.parametrize(
    "call",
    [
        lambda me, db: stories.delete_story_endpoint(uuid4(), profile=me, db=db),
        lambda me, db: routes.delete_route_endpoint(uuid4(), profile=me, db=db),
        lambda me, db: guides.delete_guide_endpoint(uuid4(), profile=me, db=db),
    ],
)
def test_cannot_delete_someone_elses(call):
    with pytest.raises(HTTPException) as err:
        call(SimpleNamespace(id=uuid4()), _db([uuid4()]))
    assert err.value.status_code == 403


# Reads of a rider's own items, which nobody else may see.
_PRIVATE_READS = (
    (stories, "/stories"),
    (stories, "/stories/{story_id}"),
    (stories, "/stories/{story_id}/map"),
    (stories, "/stories/{story_id}/stats"),
    (stories, "/stories/{story_id}/activities"),
    (guides, "/guides"),
    (guides, "/guides/{guide_id}"),
    (routes, "/routes/{route_id}"),
)


@pytest.mark.parametrize("module,path", _PRIVATE_READS)
def test_reading_a_riders_items_needs_a_signed_in_rider(module, path):
    [route] = [r for r in module.router.routes if r.path == path and "GET" in r.methods]
    assert get_current_profile in _calls(route.dependant)


@pytest.mark.parametrize(
    "call",
    [
        lambda me, db: stories.get_story_endpoint(uuid4(), profile=me, db=db),
        lambda me, db: stories.get_story_map_endpoint(uuid4(), profile=me, db=db),
        lambda me, db: stories.get_story_stats_endpoint(uuid4(), profile=me, db=db),
        lambda me, db: stories.get_story_activities_endpoint(uuid4(), limit=10, cursor=None, profile=me, db=db),
        lambda me, db: routes.get_route_endpoint(uuid4(), profile=me, db=db),
        lambda me, db: guides.get_guide_endpoint(uuid4(), profile=me, db=db),
    ],
)
def test_cannot_read_someone_elses(call):
    with pytest.raises(HTTPException) as err:
        call(SimpleNamespace(id=uuid4()), _db([uuid4()]))
    assert err.value.status_code == 403


def test_the_guide_list_holds_only_your_own(monkeypatch):
    me = uuid4()
    mine = SimpleNamespace(id=uuid4(), title="Mine", summary=None, text=None, time_updated=datetime(2026, 1, 1), image_url=None,
                           profiles=[SimpleNamespace(profile_id=me, profile=SimpleNamespace(id=me, user="me", avatar=None))])
    theirs = SimpleNamespace(id=uuid4(), title="Theirs", summary=None, text=None, time_updated=datetime(2026, 1, 1), image_url=None,
                             profiles=[SimpleNamespace(profile_id=uuid4(), profile=SimpleNamespace(id=uuid4(), user="x", avatar=None))])
    monkeypatch.setattr(guides, "get_all_guides_with_authors", lambda db: [mine, theirs])
    listed = guides.get_all_guides_endpoint(profile=SimpleNamespace(id=me), db=MagicMock())
    assert [g.title for g in listed] == ["Mine"]


def test_there_is_no_forum():
    import app.api.v1 as api

    assert not hasattr(api, "forums")
    assert not any("forum" in (getattr(r, "tags", None) or [""])[0] for r in app.routes if getattr(r, "tags", None))
