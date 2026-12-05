"""Cycle Travels' files on the shared lfd-media store (learnfromdata/shared/media).

Bucket ``cycletravels-media`` (Cloudflare R2), private: ride photos, videos and
GPX are the user's own, so the API checks access and redirects to a signed link.
Without ``MEDIA_*`` variables (local runs, tests) files go to ``MEDIA_LOCAL_DIR``.

Keys: ``uploads/<file>`` (route/story/guide/profile images and ride media),
``gpx/<profile>/<activity>.gpx`` and ``routes/...`` (GPX, see route_gpx).
"""
from __future__ import annotations

import os

from lfd_media import MediaConfig, MediaStore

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


def media_response(key: str, media_type: str | None = None, *, private: bool):
    """Serve a stored file: a redirect to a one-hour signed link (bucket), or
    the bytes (local). The caller has already checked who may see it."""
    from fastapi import HTTPException
    from fastapi.responses import RedirectResponse, Response
    from lfd_media import content_type_for

    store = get_media()
    url = store.signed_url(key)
    if url:
        return RedirectResponse(url, status_code=302)
    data = store.get(key)
    if data is None:
        raise HTTPException(status_code=404, detail="Not found")
    cache = "private, max-age=2592000" if private else "public, max-age=2592000, immutable"
    return Response(data, media_type=media_type or content_type_for(key), headers={"Cache-Control": cache})
