"""Moving off the volume: the startup sync copies what the bucket lacks."""
import os

os.environ.setdefault("SQLALCHEMY_DATABASE_URI", "postgresql://test:test@localhost/test")

from lfd_media import MediaConfig, MediaStore

from app.services import media


class FakeS3:
    def __init__(self, keys=()):
        self.objects = {k: b"old" for k in keys}

    def put_object(self, Bucket, Key, Body, ContentType, **extra):
        self.objects[Key] = Body

    def list_objects_v2(self, Bucket, Prefix, ContinuationToken=None):
        return {"Contents": [{"Key": k} for k in self.objects if k.startswith(Prefix)], "IsTruncated": False}

    def generate_presigned_url(self, op, Params, ExpiresIn):
        return "https://signed/" + Params["Key"]


def test_sync_uploads_missing_only_and_serves_volume_meanwhile(tmp_path, monkeypatch):
    (tmp_path / "uploads").mkdir()
    (tmp_path / "uploads" / "a.jpg").write_bytes(b"a")
    (tmp_path / "gpx" / "p").mkdir(parents=True)
    (tmp_path / "gpx" / "p" / "1.gpx").write_bytes(b"new")
    monkeypatch.setenv("RAILWAY_VOLUME_MOUNT_PATH", str(tmp_path))
    s3 = FakeS3(keys=["gpx/p/1.gpx"])
    store = MediaStore(MediaConfig(bucket="cycletravels-media", access_key_id="k", secret_access_key="s"), client=s3)
    monkeypatch.setattr(media, "_media", store)

    media._syncing.set()
    served = media.media_response("uploads/a.jpg", private=True)
    assert served.status_code == 200 and str(served.path).endswith("a.jpg")

    assert media.sync_volume_to_bucket() == {"uploaded": 1, "present": 1, "failed": 0}
    assert s3.objects["gpx/p/1.gpx"] == b"old"  # the bucket's copy wins
    assert not media._syncing.is_set()
    redirected = media.media_response("uploads/a.jpg", private=True)
    assert redirected.status_code == 302
    assert redirected.headers["location"] == "https://signed/uploads/a.jpg"
