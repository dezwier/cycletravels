"""Compress the photos and videos stored before uploads were compressed (one-off backfill).

Ride media: queues a `media` job for every photo or video not compressed yet; the worker
works them one at a time. Story, route, guide and profile images (`/images/files/<name>`):
compressed here, their links moved to the .webp.

    python -m scripts.compress_media            # on the worker: railway ssh -s worker
    python -m scripts.compress_media --dry-run  # only count
"""

from __future__ import annotations

import argparse
import re

from app.db.session import SessionLocal
from app.models.activity_media import ActivityMedia
from app.models.guide import Guide
from app.models.profile import Profile
from app.models.route import Route
from app.models.story import Story
from app.services.activity_media import needs_compression
from app.services.job_queue import enqueue_media_compression
from app.services.media import get_media, upload_key
from app.services.media_compress import compress_image, compressed_name

_IMAGE_LINK = re.compile(r"/images/files/([0-9a-fA-F-]{36}\.[A-Za-z]+)$")


def ride_media(db, dry_run: bool) -> int:
    rows = [row for row in db.query(ActivityMedia).all() if needs_compression(row)]
    if not dry_run:
        for row in rows:
            enqueue_media_compression(row.id)
    return len(rows)


def linked_images(db, dry_run: bool) -> int:
    store, done = get_media(), 0
    for model in (Story, Route, Guide, Profile):
        for row in db.query(model).filter(model.image_url.like("%/images/files/%")).all():
            match = _IMAGE_LINK.search(row.image_url or "")
            new = compressed_name(match.group(1), "image") if match else None
            if new is None:
                continue
            done += 1
            if dry_run:
                continue
            old = match.group(1)
            if not store.exists(upload_key(new)):
                data = store.get(upload_key(old))
                if data is None:
                    print(f"missing {old} ({model.__tablename__} {row.id})")
                    continue
                store.put(upload_key(new), compress_image(data))
            row.image_url = row.image_url[: match.start(1)] + new
            db.commit()
            still_used = any(
                db.query(m).filter(m.image_url.like(f"%/images/files/{old}")).first()
                for m in (Story, Route, Guide, Profile)
            )
            if not still_used:
                store.delete(upload_key(old))
    return done


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    db = SessionLocal()
    try:
        queued = ride_media(db, args.dry_run)
        linked = linked_images(db, args.dry_run)
    finally:
        db.close()
    verb = "would" if args.dry_run else "did"
    print(f"ride media: {verb} queue {queued}; linked images: {verb} compress {linked}")


if __name__ == "__main__":
    main()
