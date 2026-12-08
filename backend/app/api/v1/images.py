import uuid
from pathlib import Path

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from lfd_media import content_type_for
from lfd_media.optimize import standard_image

from app.core.config import settings
from app.core.dependencies import get_current_profile
from app.models.profile import Profile
from app.services.media import get_media, media_response, upload_key

router = APIRouter()


@router.post("/images/upload")
async def upload_image(file: UploadFile = File(...), _profile: Profile = Depends(get_current_profile)):
    """
    Upload an image file and return the URL to access it.
    The image will be stored in the configured storage path.
    """
    # Validate file extension
    file_ext = Path(file.filename).suffix.lower()
    if file_ext not in settings.ALLOWED_IMAGE_EXTENSIONS:
        raise HTTPException(
            status_code=400,
            detail=f"Invalid file type. Allowed extensions: {', '.join(settings.ALLOWED_IMAGE_EXTENSIONS)}"
        )

    # Read file content and check size
    content = await file.read()
    file_size_mb = len(content) / (1024 * 1024)
    if file_size_mb > settings.MAX_IMAGE_SIZE_MB:
        raise HTTPException(
            status_code=400,
            detail=f"File too large. Maximum size: {settings.MAX_IMAGE_SIZE_MB}MB"
        )

    file_id = str(uuid.uuid4())
    filename, content = standard_image(f"{file_id}{file_ext}", content)
    try:
        get_media().put(upload_key(filename), content)
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Failed to save image: {str(e)}")

    # Return the URL to access the image
    # The image will be served via static files at /api/v1/images/files/{filename}
    image_url = f"/api/v1/images/files/{filename}"
    return {"url": image_url, "filename": filename}


@router.get("/images/files/{filename}")
async def get_uploaded_image(filename: str):
    """An uploaded image: a redirect to a signed link, or the bytes locally."""
    if not filename or "/" in filename or filename.startswith("."):
        raise HTTPException(status_code=403, detail="Access denied")
    key = upload_key(filename)
    if Path(filename).suffix.lower() not in (".webp", ".gif") and not get_media().exists(key):
        # Compressed images keep their UUID and become .webp: an old link finds them too.
        key = upload_key(f"{Path(filename).stem}.webp")
    return media_response(key, content_type_for(key), private=False)
