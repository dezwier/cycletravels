"""Delete a profile's data or the whole account (learnfromdata shared/account/SPEC.md)."""

from __future__ import annotations

import logging
from pathlib import Path

from sqlalchemy.orm import Session

from app.core.config import settings
from lfd_account import delete_user as delete_firebase_user
from app.models.activity_ingest_batch import ActivityIngestBatch
from app.models.activity_media import ActivityMedia
from app.models.activity_sync_job import ActivitySyncJob
from app.models.connected_account import ConnectedAccount
from app.models.guide import Guide
from app.models.guide_profile import GuideProfile
from app.models.message import Message
from app.models.profile import Profile
from app.models.route import Route
from app.models.route_profile import RouteProfile
from app.models.story import Story
from app.models.story_profile import StoryProfile
from app.models.user_activity import UserActivity
from app.services.gpx_storage import get_gpx_storage

logger = logging.getLogger(__name__)

_IMAGE_URL_PREFIX = "/api/v1/images/files/"


def _image_file(url: str | None) -> Path | None:
    """The local file behind an uploaded image URL, if it is one of ours."""
    if not url or not url.startswith(_IMAGE_URL_PREFIX):
        return None
    name = url[len(_IMAGE_URL_PREFIX):]
    if not name or "/" in name or name.startswith("."):
        return None
    return Path(settings.IMAGE_STORAGE_PATH) / name


def _owned_alone(db: Session, link, key: str, profile_id) -> list:
    """Ids of items linked to this profile and to no other profile."""
    column = getattr(link, key)
    mine = [row[0] for row in db.query(column).filter(link.profile_id == profile_id).all()]
    if not mine:
        return []
    shared = {
        row[0]
        for row in db.query(column)
        .filter(column.in_(mine), link.profile_id != profile_id)
        .distinct()
        .all()
    }
    return [item for item in mine if item not in shared]


def delete_profile_data(db: Session, profile: Profile) -> None:
    """Delete everything the rider created; keep the profile and sign-in.

    Rides, their photos and GPX files, sync history, messages, and the stories,
    routes and guides only this rider is on. Shared ones only lose this rider.
    Connected providers stay connected but start syncing from scratch.
    """
    pid = profile.id
    files: list[Path] = []
    gpx_keys: list[str] = []

    media = db.query(ActivityMedia).filter(ActivityMedia.profile_id == pid).all()
    files += [Path(settings.IMAGE_STORAGE_PATH) / row.filename for row in media]
    gpx_keys += [
        row[0]
        for row in db.query(UserActivity.gpx_storage_key)
        .filter(UserActivity.profile_id == pid, UserActivity.gpx_storage_key.isnot(None))
        .all()
    ]

    story_ids = _owned_alone(db, StoryProfile, "story_id", pid)
    route_ids = _owned_alone(db, RouteProfile, "route_id", pid)
    guide_ids = _owned_alone(db, GuideProfile, "guide_id", pid)
    for story in db.query(Story).filter(Story.id.in_(story_ids)).all() if story_ids else []:
        files.append(_image_file(story.image_url))
    for route in db.query(Route).filter(Route.id.in_(route_ids)).all() if route_ids else []:
        files.append(_image_file(route.image_url))
        if route.gpx_storage_key:
            gpx_keys.append(route.gpx_storage_key)
    for guide in db.query(Guide).filter(Guide.id.in_(guide_ids)).all() if guide_ids else []:
        files.append(_image_file(guide.image_url))

    bulk = {"synchronize_session": False}
    db.query(ActivityMedia).filter(ActivityMedia.profile_id == pid).delete(**bulk)
    db.query(UserActivity).filter(UserActivity.profile_id == pid).update(
        {UserActivity.duplicate_of_id: None}, **bulk
    )
    db.query(UserActivity).filter(UserActivity.profile_id == pid).delete(**bulk)
    db.query(ActivitySyncJob).filter(ActivitySyncJob.profile_id == pid).delete(**bulk)
    db.query(ActivityIngestBatch).filter(ActivityIngestBatch.profile_id == pid).delete(**bulk)
    db.query(Message).filter(Message.profile_id == pid).delete(**bulk)

    db.query(StoryProfile).filter(StoryProfile.profile_id == pid).delete(**bulk)
    if story_ids:
        db.query(UserActivity).filter(UserActivity.story_id.in_(story_ids)).update(
            {UserActivity.story_id: None}, **bulk
        )
        db.query(Story).filter(Story.id.in_(story_ids)).delete(**bulk)
    db.query(RouteProfile).filter(RouteProfile.profile_id == pid).delete(**bulk)
    if route_ids:
        db.query(Story).filter(Story.route_id.in_(route_ids)).update({Story.route_id: None}, **bulk)
        db.query(Route).filter(Route.id.in_(route_ids)).delete(**bulk)
    db.query(GuideProfile).filter(GuideProfile.profile_id == pid).delete(**bulk)
    if guide_ids:
        db.query(Guide).filter(Guide.id.in_(guide_ids)).delete(**bulk)

    db.query(ConnectedAccount).filter(ConnectedAccount.profile_id == pid).update(
        {ConnectedAccount.cursor: None, ConnectedAccount.last_synced_at: None}, **bulk
    )
    for field in ("trips_done", "countries_done", "days_ridden", "tiles_done"):
        setattr(profile, field, 0)
    profile.km_ridden = 0.0
    profile.elevation_done = 0.0
    db.commit()

    _remove_files(files, gpx_keys)


def delete_account(db: Session, profile: Profile) -> None:
    """Delete the Firebase user, then every row and file of the profile.

    Firebase goes first: if it fails nothing is deleted and the rider can retry.
    """
    delete_firebase_user(profile.firebase_uid)
    photo = _image_file(profile.image_url)
    delete_profile_data(db, profile)
    db.query(ConnectedAccount).filter(ConnectedAccount.profile_id == profile.id).delete(
        synchronize_session=False
    )
    db.delete(profile)
    db.commit()
    _remove_files([photo], [])


def _remove_files(files: list[Path | None], gpx_keys: list[str]) -> None:
    for path in files:
        if path is None:
            continue
        try:
            path.unlink(missing_ok=True)
        except OSError as exc:
            logger.warning("Could not delete %s: %s", path, exc)
    storage = get_gpx_storage()
    for key in gpx_keys:
        try:
            storage.delete(key)
        except Exception as exc:  # storage errors must not undo a committed delete
            logger.warning("Could not delete GPX %s: %s", key, exc)
