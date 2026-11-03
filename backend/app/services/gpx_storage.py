from __future__ import annotations

import logging
from pathlib import Path

from app.core.config import settings

logger = logging.getLogger(__name__)


class GpxStorage:
    """S3-compatible object storage with a local-disk fallback for development."""

    def __init__(self) -> None:
        self._client = None
        self._bucket = settings.S3_BUCKET
        if settings.S3_ENDPOINT and settings.S3_BUCKET and settings.S3_ACCESS_KEY and settings.S3_SECRET_KEY:
            import boto3
            from botocore.client import Config

            # Railway buckets use virtual-hosted–style URLs (bucket as subdomain).
            self._client = boto3.client(
                "s3",
                endpoint_url=settings.S3_ENDPOINT,
                aws_access_key_id=settings.S3_ACCESS_KEY,
                aws_secret_access_key=settings.S3_SECRET_KEY,
                region_name=settings.S3_REGION or "auto",
                config=Config(
                    signature_version="s3v4",
                    s3={"addressing_style": "virtual"},
                ),
            )
            logger.info(
                "GPX storage using S3 bucket %s at %s",
                self._bucket,
                settings.S3_ENDPOINT,
            )

    def put(self, key: str, data: bytes) -> str:
        if self._client is not None:
            self._client.put_object(
                Bucket=self._bucket,
                Key=key,
                Body=data,
                ContentType="application/gpx+xml",
            )
            return key
        path = self._local_path(key)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return key

    def get(self, key: str) -> bytes | None:
        if not key:
            return None
        if self._client is not None:
            try:
                obj = self._client.get_object(Bucket=self._bucket, Key=key)
                return obj["Body"].read()
            except Exception:
                logger.warning("Failed to read S3 object %s", key, exc_info=True)
                return None
        path = self._local_path(key)
        if path.exists():
            return path.read_bytes()
        return None

    def delete(self, key: str) -> None:
        if not key:
            return
        if self._client is not None:
            try:
                self._client.delete_object(Bucket=self._bucket, Key=key)
            except Exception:
                logger.warning("Failed to delete S3 object %s", key, exc_info=True)
            return
        path = self._local_path(key)
        if path.exists():
            path.unlink()

    def _local_path(self, key: str) -> Path:
        root = Path(settings.GPX_STORAGE_PATH).resolve()
        path = (root / key).resolve()
        if not path.is_relative_to(root):
            raise ValueError("Invalid storage key")
        return path


_storage: GpxStorage | None = None


def get_gpx_storage() -> GpxStorage:
    global _storage
    if _storage is None:
        _storage = GpxStorage()
    return _storage


def gpx_key(profile_id, activity_id) -> str:
    return f"gpx/{profile_id}/{activity_id}.gpx"
