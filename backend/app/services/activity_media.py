"""Photos and videos attached to one ride."""

from __future__ import annotations

import re
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from uuid import UUID, uuid4

from fastapi import UploadFile
from lfd_media import MediaStore
from lfd_media.optimize import (
    IMAGE_EXTENSIONS as CONVERTIBLE_IMAGES,
)
from lfd_media.optimize import (
    image_webp,
    mp4_name,
    standard_image,
    video_mp4_file,
    webp_name,
)
from sqlalchemy.orm import Session

from app.core.config import settings
from app.models.activity_media import ActivityMedia
from app.models.profile import Profile
from app.models.user_activity import UserActivity
from app.schemas.activity_media import ActivityMediaOut
from app.services.media import upload_key

IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".gif", ".webp", ".heic", ".heif"}
VIDEO_EXTENSIONS = {".mp4", ".mov"}
_CHUNK = 1024 * 1024
_FILENAME = re.compile(
    r"^[0-9a-fA-F-]{36}\.(jpg|jpeg|png|gif|webp|heic|heif|mp4|mov)$"
)

_CONTENT_TYPES = {
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".png": "image/png",
    ".gif": "image/gif",
    ".webp": "image/webp",
    ".heic": "image/heic",
    ".heif": "image/heif",
    ".mp4": "video/mp4",
    ".mov": "video/quicktime",
}


class MediaRejected(Exception):
    def __init__(self, status_code: int, detail: str):
        super().__init__(detail)
        self.status_code = status_code
        self.detail = detail


def kind_for(filename: str) -> str | None:
    ext = Path(filename or "").suffix.lower()
    if ext in IMAGE_EXTENSIONS:
        return "image"
    if ext in VIDEO_EXTENSIONS:
        return "video"
    return None


def content_type_for(filename: str) -> str:
    ext = Path(filename or "").suffix.lower()
    return _CONTENT_TYPES.get(ext, "application/octet-stream")


def parse_captured_at(value: str) -> datetime:
    text = (value or "").strip()
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    parsed = datetime.fromisoformat(text)
    if parsed.tzinfo is not None:
        return parsed.astimezone(timezone.utc).replace(tzinfo=None)
    return parsed


def _owned_activity(db: Session, profile_id: UUID, activity_id: UUID):
    return (
        db.query(UserActivity)
        .filter(UserActivity.id == activity_id, UserActivity.profile_id == profile_id)
        .one_or_none()
    )


def _media_url(filename: str) -> str:
    return f"{settings.API_V1_STR}/activities/media/files/{filename}"


def media_sort_key(row) -> tuple:
    order = getattr(row, "sort_order", None)
    if order is None:
        order = 0
    return (
        order,
        getattr(row, "captured_at", None) or datetime.min,
        getattr(row, "created_at", None) or datetime.min,
        str(getattr(row, "id", "")),
    )


def to_media_out(row) -> ActivityMediaOut:
    order = getattr(row, "sort_order", None)
    return ActivityMediaOut(
        id=row.id,
        kind=row.kind,
        url=_media_url(row.filename),
        captured_at=row.captured_at,
        source_asset_id=getattr(row, "source_asset_id", None),
        sort_order=0 if order is None else int(order),
    )


def list_activity_media(
    db: Session, profile: Profile, activity_id: UUID
) -> list[ActivityMediaOut] | None:
    if _owned_activity(db, profile.id, activity_id) is None:
        return None
    rows = (
        db.query(ActivityMedia)
        .filter(
            ActivityMedia.activity_id == activity_id,
            ActivityMedia.profile_id == profile.id,
        )
        .order_by(
            ActivityMedia.sort_order.asc(),
            ActivityMedia.captured_at.asc(),
            ActivityMedia.created_at.asc(),
        )
        .all()
    )
    rows = list(rows)
    rows.sort(key=media_sort_key)
    return [to_media_out(row) for row in rows]


def store_media_upload(
    upload: UploadFile,
    store: MediaStore,
    *,
    max_image_bytes: int,
    max_video_bytes: int,
) -> tuple[str, str]:
    kind = kind_for(upload.filename or "")
    if kind is None:
        allowed = ", ".join(sorted(IMAGE_EXTENSIONS | VIDEO_EXTENSIONS))
        raise MediaRejected(400, f"Invalid file type. Allowed extensions: {allowed}")
    ext = Path(upload.filename or "").suffix.lower()
    limit = max_image_bytes if kind == "image" else max_video_bytes
    filename = f"{uuid4()}{ext}"
    out = bytearray()
    while True:
        chunk = upload.file.read(_CHUNK)
        if not chunk:
            break
        out += chunk
        if len(out) > limit:
            raise MediaRejected(
                400,
                "File too large. "
                f"Maximum size: {limit // (1024 * 1024)}MB",
            )
    if not out:
        raise MediaRejected(400, "Empty file")
    data = bytes(out)
    if kind == "image":
        filename, data = standard_image(filename, data)
    store.put(upload_key(filename), data)
    return filename, kind


def compressed_name(filename: str, kind: str) -> str | None:
    """The name a stored ride file gets in the standard format, or None if it keeps it."""
    ext = Path(filename).suffix.lower()
    if kind == "video" and ext in VIDEO_EXTENSIONS:
        return mp4_name(filename)
    if kind == "image" and ext in CONVERTIBLE_IMAGES - {".webp"}:
        return webp_name(filename)
    return None


def needs_compression(row) -> bool:
    """A photo or video stored before compression (an .mp4 counts as done)."""
    return compressed_name(row.filename, row.kind) not in (None, row.filename)


def compress_stored_media(db: Session, media_id: UUID, store: MediaStore) -> dict:
    """The `media` job: swap a stored photo or video for its compressed version."""
    row = db.query(ActivityMedia).filter(ActivityMedia.id == media_id).one_or_none()
    if row is None:
        return {"skipped": "deleted"}
    old = row.filename
    new = compressed_name(old, row.kind)
    if new is None:
        return {"skipped": "compressed"}
    data = store.get(upload_key(old))
    if data is None:
        return {"skipped": "missing"}
    before = len(data)
    if row.kind == "video":
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "in"
            src.write_bytes(data)
            del data  # ffmpeg needs the memory
            small = video_mp4_file(src)
    else:
        small = image_webp(data)
    if new == old and len(small) >= before:
        return {"skipped": "already small", "bytes": before}
    store.put(upload_key(new), small)
    row.filename = new
    db.commit()
    if new != old:
        store.delete(upload_key(old))
    return {"filename": new, "before": before, "after": len(small)}


def add_activity_media(
    db: Session,
    profile: Profile,
    activity_id: UUID,
    upload: UploadFile,
    captured_at: datetime,
    *,
    source_asset_id: str | None = None,
    store: MediaStore,
    max_image_bytes: int,
    max_video_bytes: int,
) -> ActivityMediaOut | None:
    if _owned_activity(db, profile.id, activity_id) is None:
        return None
    filename, kind = store_media_upload(
        upload,
        store,
        max_image_bytes=max_image_bytes,
        max_video_bytes=max_video_bytes,
    )
    row = ActivityMedia(
        id=uuid4(),
        activity_id=activity_id,
        profile_id=profile.id,
        kind=kind,
        filename=filename,
        source_asset_id=(source_asset_id or "").strip() or None,
        sort_order=0,
        captured_at=captured_at,
        created_at=datetime.now(timezone.utc).replace(tzinfo=None),
    )
    db.add(row)
    db.commit()
    return to_media_out(row)


def reorder_activity_media(
    db: Session,
    profile: Profile,
    activity_id: UUID,
    ids: list[UUID],
) -> bool | None:
    if _owned_activity(db, profile.id, activity_id) is None:
        return None
    rows = (
        db.query(ActivityMedia)
        .filter(
            ActivityMedia.activity_id == activity_id,
            ActivityMedia.profile_id == profile.id,
        )
        .all()
    )
    by_id = {row.id: row for row in rows}
    ranked: list[ActivityMedia] = []
    seen: set[UUID] = set()
    for media_id in ids:
        row = by_id.get(media_id)
        if row is None or row.id in seen:
            continue
        ranked.append(row)
        seen.add(row.id)
    leftover = [row for row in rows if row.id not in seen]
    leftover.sort(key=media_sort_key)
    for index, row in enumerate(ranked + leftover):
        row.sort_order = index
    db.commit()
    return True


def delete_activity_media(
    db: Session,
    profile: Profile,
    activity_id: UUID,
    media_id: UUID,
    store: MediaStore,
) -> bool | None:
    if _owned_activity(db, profile.id, activity_id) is None:
        return None
    row = (
        db.query(ActivityMedia)
        .filter(
            ActivityMedia.id == media_id,
            ActivityMedia.activity_id == activity_id,
            ActivityMedia.profile_id == profile.id,
        )
        .one_or_none()
    )
    if row is None:
        return False
    filename = row.filename
    db.delete(row)
    db.commit()
    store.delete(upload_key(filename))
    return True


def resolve_media_file(
    db: Session, profile: Profile, filename: str
) -> tuple[str, str] | None:
    """(store key, content type) of the owner's media file, or None."""
    if not _FILENAME.match(filename or ""):
        raise MediaRejected(400, "Invalid filename")
    # A compressed file keeps the UUID and changes extension: an old link finds it too.
    stem = Path(filename).stem
    row = (
        db.query(ActivityMedia)
        .filter(
            ActivityMedia.filename.like(f"{stem}.%"),
            ActivityMedia.profile_id == profile.id,
        )
        .one_or_none()
    )
    if row is None:
        return None
    return upload_key(row.filename), content_type_for(row.filename)
