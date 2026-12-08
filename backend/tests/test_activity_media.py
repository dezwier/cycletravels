import io
import os
from datetime import datetime

os.environ.setdefault(
    "SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test"
)
from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from fastapi import HTTPException, UploadFile
from lfd_media import MediaConfig, MediaStore

from app.api.v1.activities import get_activity_media, post_activity_media
from app.models.activity_media import ActivityMedia
from app.models.user_activity import UserActivity
from app.services.activity_media import (
    MediaRejected,
    add_activity_media,
    content_type_for,
    delete_activity_media,
    list_activity_media,
    reorder_activity_media,
    resolve_media_file,
    store_media_upload,
)


def _store(root):
    return MediaStore(MediaConfig(local_dir=str(root)))


def _files(root):
    return [p for p in root.rglob("*") if p.is_file()]


def _uploaded(root, name):
    path = root / "uploads" / name
    path.parent.mkdir(parents=True, exist_ok=True)
    return path


def _profile():
    return SimpleNamespace(id=uuid4())


def _upload(name: str, payload: bytes) -> UploadFile:
    return UploadFile(filename=name, file=io.BytesIO(payload))


class _MediaQuery:
    def __init__(self, rows, one=None):
        self.rows = rows
        self.one = one

    def filter(self, *args, **kwargs):
        return self

    def order_by(self, *args, **kwargs):
        return self

    def all(self):
        return list(self.rows)

    def one_or_none(self):
        if self.one is not None:
            return self.one()
        return self.rows[0] if self.rows else None


def _db(activity, media):
    db = MagicMock()

    def query(model):
        if model is UserActivity:
            return _MediaQuery([], one=lambda: activity)
        if model is ActivityMedia:
            return _MediaQuery(media, one=lambda: media[0] if media else None)
        raise AssertionError(model)

    db.query.side_effect = query
    db.add.side_effect = media.append
    return db


def test_store_image_and_video(tmp_path):
    image_name, image_kind = store_media_upload(
        _upload("shot.JPG", b"\xff\xd8\xff"),
        _store(tmp_path),
        max_image_bytes=1024,
        max_video_bytes=1024,
    )
    video_name, video_kind = store_media_upload(
        _upload("clip.mp4", b"\x00\x00\x00"),
        _store(tmp_path),
        max_image_bytes=1024,
        max_video_bytes=1024,
    )
    assert image_kind == "image"
    assert video_kind == "video"
    assert (tmp_path / "uploads" / image_name).is_file()
    assert (tmp_path / "uploads" / video_name).is_file()
    assert content_type_for(image_name) == "image/jpeg"
    assert content_type_for(video_name) == "video/mp4"


def test_store_rejects_bad_type_and_oversize(tmp_path):
    with pytest.raises(MediaRejected) as bad:
        store_media_upload(
            _upload("notes.txt", b"hello"),
            _store(tmp_path),
            max_image_bytes=1024,
            max_video_bytes=1024,
        )
    assert bad.value.status_code == 400
    assert _files(tmp_path) == []

    with pytest.raises(MediaRejected) as image:
        store_media_upload(
            _upload("big.jpg", b"abcdef"),
            _store(tmp_path),
            max_image_bytes=4,
            max_video_bytes=1024,
        )
    assert image.value.status_code == 400
    assert _files(tmp_path) == []

    with pytest.raises(MediaRejected) as video:
        store_media_upload(
            _upload("big.mov", b"abcdef"),
            _store(tmp_path),
            max_image_bytes=1024,
            max_video_bytes=4,
        )
    assert video.value.status_code == 400
    assert _files(tmp_path) == []


def test_other_profile_cannot_list_or_upload(tmp_path):
    profile = _profile()
    activity_id = uuid4()
    db = _db(None, [])
    assert list_activity_media(db, profile, activity_id) is None
    created = add_activity_media(
        db,
        profile,
        activity_id,
        _upload("shot.jpg", b"\xff\xd8"),
        datetime(2024, 6, 1, 8, 0),
        store=_store(tmp_path),
        max_image_bytes=1024,
        max_video_bytes=1024,
    )
    assert created is None
    assert _files(tmp_path) == []
    db.add.assert_not_called()


def test_owner_uploads_and_lists_in_capture_order(tmp_path):
    profile = _profile()
    activity_id = uuid4()
    activity = SimpleNamespace(id=activity_id, profile_id=profile.id)
    media = []
    db = _db(activity, media)
    later = add_activity_media(
        db,
        profile,
        activity_id,
        _upload("later.jpg", b"\xff\xd8"),
        datetime(2024, 6, 1, 9, 0),
        store=_store(tmp_path),
        max_image_bytes=1024,
        max_video_bytes=1024,
    )
    earlier = add_activity_media(
        db,
        profile,
        activity_id,
        _upload("earlier.mp4", b"\x00\x00"),
        datetime(2024, 6, 1, 8, 0),
        store=_store(tmp_path),
        max_image_bytes=1024,
        max_video_bytes=1024,
    )
    listed = list_activity_media(db, profile, activity_id)
    assert [item.id for item in listed] == [earlier.id, later.id]
    assert listed[0].kind == "video"
    assert listed[0].url.endswith(media[1].filename)
    assert listed[1].kind == "image"


def test_owner_can_reorder_media(tmp_path):
    profile = _profile()
    activity_id = uuid4()
    activity = SimpleNamespace(id=activity_id, profile_id=profile.id)
    media = []
    db = _db(activity, media)
    later = add_activity_media(
        db,
        profile,
        activity_id,
        _upload("later.jpg", b"\xff\xd8"),
        datetime(2024, 6, 1, 9, 0),
        store=_store(tmp_path),
        max_image_bytes=1024,
        max_video_bytes=1024,
    )
    earlier = add_activity_media(
        db,
        profile,
        activity_id,
        _upload("earlier.mp4", b"\x00\x00"),
        datetime(2024, 6, 1, 8, 0),
        store=_store(tmp_path),
        max_image_bytes=1024,
        max_video_bytes=1024,
    )
    assert reorder_activity_media(db, profile, activity_id, [later.id, earlier.id])
    listed = list_activity_media(db, profile, activity_id)
    assert [item.id for item in listed] == [later.id, earlier.id]
    assert [item.sort_order for item in listed] == [0, 1]


def test_owner_can_delete_media(tmp_path):
    profile = _profile()
    activity_id = uuid4()
    media_id = uuid4()
    filename = f"{uuid4()}.jpg"
    _uploaded(tmp_path, filename).write_bytes(b"\xff\xd8")
    row = SimpleNamespace(
        id=media_id,
        activity_id=activity_id,
        profile_id=profile.id,
        filename=filename,
    )
    activity = SimpleNamespace(id=activity_id, profile_id=profile.id)
    db = _db(activity, [row])
    assert delete_activity_media(db, profile, activity_id, media_id, _store(tmp_path)) is True
    assert not (tmp_path / "uploads" / filename).exists()
    db.delete.assert_called_once_with(row)
    assert (
        delete_activity_media(_db(None, []), profile, activity_id, media_id, _store(tmp_path))
        is None
    )


def test_file_is_private_to_the_owner(tmp_path):
    profile = _profile()
    filename = f"{uuid4()}.jpg"
    _uploaded(tmp_path, filename).write_bytes(b"\xff\xd8")
    row = SimpleNamespace(filename=filename, profile_id=profile.id)
    owned = resolve_media_file(_db(None, [row]), profile, filename)
    assert owned is not None
    assert owned[0] == f"uploads/{filename}"
    assert owned[1] == "image/jpeg"
    hidden = resolve_media_file(_db(None, []), profile, filename)
    assert hidden is None
    with pytest.raises(MediaRejected):
        resolve_media_file(_db(None, [row]), profile, "../secret.jpg")


def test_media_routes_hide_missing_rides_and_reject_bad_timestamps():
    profile = _profile()
    activity_id = uuid4()
    db = _db(None, [])
    with pytest.raises(HTTPException) as missing:
        get_activity_media(activity_id, profile, db)
    assert missing.value.status_code == 404
    with pytest.raises(HTTPException) as bad_time:
        post_activity_media(
            activity_id,
            _upload("shot.jpg", b"\xff\xd8"),
            "not-a-date",
            profile,
            db,
        )
    assert bad_time.value.status_code == 400


def _photo(fmt: str, size=(3000, 2000)) -> bytes:
    import pillow_heif
    from PIL import Image

    pillow_heif.register_heif_opener()
    out = io.BytesIO()
    Image.new("RGB", size, (200, 80, 40)).save(out, fmt)
    return out.getvalue()


@pytest.mark.parametrize(("name", "fmt"), [("shot.HEIC", "HEIF"), ("shot.jpg", "JPEG"), ("shot.png", "PNG")])
def test_photos_are_stored_as_small_webp(tmp_path, name, fmt):
    from PIL import Image

    filename, kind = store_media_upload(
        _upload(name, _photo(fmt)), _store(tmp_path), max_image_bytes=10**8, max_video_bytes=10**8
    )
    assert kind == "image" and filename.endswith(".webp")
    with Image.open(tmp_path / "uploads" / filename) as stored:
        assert stored.format == "WEBP" and max(stored.size) == 2048
    assert content_type_for(filename) == "image/webp"


def test_unreadable_photo_and_gif_kept_as_sent(tmp_path):
    from app.services.media_compress import compressed_image_name

    assert compressed_image_name("a.jpg", b"not a photo") == ("a.jpg", b"not a photo")
    assert compressed_image_name("a.gif", b"GIF89a") == ("a.gif", b"GIF89a")


def test_media_job_swaps_old_photo_for_webp(tmp_path):
    from app.services.activity_media import compress_stored_media, needs_compression

    store = _store(tmp_path)
    name = f"{uuid4()}.heic"
    store.put(f"uploads/{name}", _photo("HEIF"))
    row = SimpleNamespace(id=uuid4(), kind="image", filename=name)
    assert needs_compression(row)
    result = compress_stored_media(_db(None, [row]), row.id, store)
    assert row.filename == name.replace(".heic", ".webp")
    assert result["filename"] == row.filename
    assert [p.name for p in _files(tmp_path)] == [row.filename]
    assert not needs_compression(row)
    assert compress_stored_media(_db(None, [row]), row.id, store) == {"skipped": "compressed"}


def test_old_link_finds_compressed_file():
    profile = _profile()
    stem = str(uuid4())
    row = SimpleNamespace(filename=f"{stem}.mp4", profile_id=profile.id)
    assert resolve_media_file(_db(None, [row]), profile, f"{stem}.mov") == (f"uploads/{stem}.mp4", "video/mp4")


@pytest.mark.skipif(__import__("shutil").which("ffmpeg") is None, reason="needs ffmpeg")
def test_video_transcoded_to_720p_mp4(tmp_path):
    import subprocess

    from app.services.media_compress import compress_video

    src = tmp_path / "in.mov"
    subprocess.run(
        ["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc=size=1080x1920:rate=60:duration=1",
         "-f", "lavfi", "-i", "sine=duration=1", "-shortest", "-c:v", "libx264", str(src)],
        check=True,
    )
    out = tmp_path / "out.mp4"
    out.write_bytes(compress_video(src.read_bytes()))
    probe = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height,codec_name",
         "-of", "csv=p=0", str(out)],
        capture_output=True, text=True, check=True,
    )
    assert probe.stdout.strip() == "h264,720,1280"
