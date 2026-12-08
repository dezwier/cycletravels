"""Uploaded photos and videos shrunk before they stay in the bucket.

Photos (JPEG, PNG, HEIC, WebP) become WebP, at most 2048 px on the long side, turned
upright from their EXIF orientation, without their EXIF (location). The API does this
while it takes the upload. GIFs stay as they are (they may be animated).

Videos (MOV, MP4) become H.264/AAC MP4, at most 720 px on the short side and 30 frames a
second, without their metadata (location). ffmpeg does this on the worker: the upload stores
the original and queues a `media` job, which swaps it for the small file.

A compressed file keeps its name's UUID and takes the new extension (abc.heic -> abc.webp),
so an old link still finds it (see activity_media.resolve_media_file).
"""

from __future__ import annotations

import io
import logging
import subprocess
import tempfile
from pathlib import Path

logger = logging.getLogger(__name__)

IMAGE_MAX_SIDE = 2048
WEBP_QUALITY = 80
VIDEO_SHORT_SIDE = 720
VIDEO_MAX_FPS = 30
VIDEO_CRF = 26
VIDEO_TIMEOUT_S = 15 * 60
# The host shows ffmpeg all its cores (48); a thread per core decoding 4K HDR iPhone video
# needs more than the worker's 1 GB. Decoding on one thread and encoding on two peaks ~400 MB.
FFMPEG_THREADS = 2

COMPRESSIBLE_IMAGES = {".jpg", ".jpeg", ".png", ".webp", ".heic", ".heif"}
VIDEOS = {".mov", ".mp4"}


def compress_image(data: bytes) -> bytes:
    """The photo as a WebP of at most IMAGE_MAX_SIDE px. Raises if it can't be read."""
    import pillow_heif
    from PIL import Image, ImageOps

    pillow_heif.register_heif_opener()
    with Image.open(io.BytesIO(data)) as source:
        image = ImageOps.exif_transpose(source)
        image.thumbnail((IMAGE_MAX_SIDE, IMAGE_MAX_SIDE), Image.Resampling.LANCZOS)
        image = image.convert("RGBA" if image.has_transparency_data else "RGB")
        out = io.BytesIO()
        image.save(out, "WEBP", quality=WEBP_QUALITY, method=4)
    return out.getvalue()


def compressed_image_name(filename: str, data: bytes) -> tuple[str, bytes]:
    """(name, bytes) to store for an uploaded photo: the WebP, or the original if it
    is a GIF or can't be read."""
    path = Path(filename)
    if path.suffix.lower() not in COMPRESSIBLE_IMAGES:
        return filename, data
    try:
        return f"{path.stem}.webp", compress_image(data)
    except Exception:  # noqa: BLE001 - an unreadable photo is still stored as sent
        logger.warning("could not compress photo %s; keeping the original", filename, exc_info=True)
        return filename, data


_SCALE = (
    "scale="
    f"w='if(gte(iw,ih),-2,trunc(min({VIDEO_SHORT_SIDE},iw)/2)*2)':"
    f"h='if(gte(iw,ih),trunc(min({VIDEO_SHORT_SIDE},ih)/2)*2,-2)'"
)


def compress_video(data: bytes) -> bytes:
    """The video as an H.264 MP4 of at most VIDEO_SHORT_SIDE px on its short side."""
    with tempfile.TemporaryDirectory() as tmp:
        src = Path(tmp) / "in"
        src.write_bytes(data)
        return compress_video_file(src)


def compress_video_file(src: Path) -> bytes:
    """compress_video for a video already on disk (the caller can let go of its bytes first:
    ffmpeg on 4K HDR video needs ~400 MB of the worker's 1 GB)."""
    dst = src.with_name(src.name + ".out.mp4")
    command = [
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
        "-threads", "1", "-i", str(src),
        "-map", "0:v:0", "-map", "0:a:0?", "-map_metadata", "-1",
        "-vf", _SCALE, "-filter_threads", "1", "-fpsmax", str(VIDEO_MAX_FPS),
        "-c:v", "libx264", "-threads", str(FFMPEG_THREADS),
        "-preset", "veryfast", "-crf", str(VIDEO_CRF),
        "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "128k",
        "-movflags", "+faststart",
        str(dst),
    ]  # fmt: skip
    try:
        done = subprocess.run(command, capture_output=True, timeout=VIDEO_TIMEOUT_S)
        if done.returncode != 0:
            detail = done.stderr.decode(errors="replace")[-500:] or "no output (killed?)"
            raise RuntimeError(f"ffmpeg exited {done.returncode}: {detail}")
        return dst.read_bytes()
    finally:
        dst.unlink(missing_ok=True)


def compressed_name(filename: str, kind: str) -> str | None:
    """The name a stored file gets once compressed, or None if it stays as it is."""
    path = Path(filename)
    ext = path.suffix.lower()
    if kind == "video" and ext in VIDEOS:
        return f"{path.stem}.mp4"
    if kind == "image" and ext in COMPRESSIBLE_IMAGES - {".webp"}:
        return f"{path.stem}.webp"
    return None
