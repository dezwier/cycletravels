"""Cycle Travels' files on the shared lfd-media store (learnfromdata/shared/media).

Bucket ``cycletravels-media`` (Cloudflare R2), private: ride photos, videos and
GPX are the user's own, so the API checks access and redirects to a signed link.
Without ``MEDIA_*`` variables (local runs, tests) files go to ``MEDIA_LOCAL_DIR``.

Keys: ``uploads/<file>`` (route/story/guide/profile images and ride media),
``gpx/<profile>/<activity>.gpx`` and ``routes/...`` (GPX, see route_gpx).
"""
from __future__ import annotations

import logging
import os
import threading
from pathlib import Path

from lfd_media import MediaConfig, MediaStore

logger = logging.getLogger(__name__)

UPLOADS = "uploads/"

_media: MediaStore | None = None


def get_media() -> MediaStore:
    global _media
    if _media is None:
        local = os.getenv("RAILWAY_VOLUME_MOUNT_PATH") or "./media"
        _media = MediaStore(MediaConfig.from_env(local_dir=local))
    return _media


def upload_key(filename: str) -> str:
    return UPLOADS + filename


# Moving off the Railway volume: until the startup sync has copied the
# volume into the bucket, files the bucket lacks are served from the volume.
_syncing = threading.Event()


def _volume() -> Path | None:
    root = os.getenv("RAILWAY_VOLUME_MOUNT_PATH")
    return Path(root) if root and Path(root).is_dir() else None


def sync_volume_to_bucket() -> dict[str, int]:
    """Upload volume files the bucket does not have yet (never overwrites)."""
    store, root = get_media(), _volume()
    counts = {"uploaded": 0, "present": 0, "failed": 0}
    if not store.uses_bucket or root is None:
        return counts
    try:
        remote = {key for key, _ in store.list("")}
        for path in sorted(p for p in root.rglob("*") if p.is_file()):
            key = path.relative_to(root).as_posix()
            if key.startswith("lost+found/"):
                continue
            if key in remote:
                counts["present"] += 1
                continue
            try:
                store.put(key, path.read_bytes())
                counts["uploaded"] += 1
            except Exception:  # noqa: BLE001
                counts["failed"] += 1
                logger.warning("media sync %s failed", key, exc_info=True)
    finally:
        _syncing.clear()
    logger.info("media sync volume to bucket: %s", counts)
    return counts


def start_background_sync() -> None:
    if get_media().uses_bucket and _volume() is not None:
        _syncing.set()
        threading.Thread(target=sync_volume_to_bucket, name="media-sync", daemon=True).start()


def media_response(key: str, media_type: str | None = None, *, private: bool):
    """Serve a stored file: a redirect to a one-hour signed link (bucket), or
    the bytes (local). The caller has already checked who may see it."""
    from fastapi import HTTPException
    from fastapi.responses import RedirectResponse, Response
    from lfd_media import content_type_for

    store = get_media()
    volume = _volume()
    if _syncing.is_set() and volume is not None and (volume / key).is_file():
        from fastapi.responses import FileResponse

        return FileResponse(volume / key, media_type=media_type or content_type_for(key))
    url = store.signed_url(key)
    if url:
        return RedirectResponse(url, status_code=302)
    data = store.get(key)
    if data is None:
        raise HTTPException(status_code=404, detail="Not found")
    cache = "private, max-age=2592000" if private else "public, max-age=2592000, immutable"
    return Response(data, media_type=media_type or content_type_for(key), headers={"Cache-Control": cache})
