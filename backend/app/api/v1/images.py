from fastapi import APIRouter, HTTPException, Query, UploadFile, File
from fastapi.responses import Response, FileResponse
import httpx
import uuid
from pathlib import Path
from app.core.config import settings

router = APIRouter()


@router.get("/images/proxy")
async def proxy_image(
    url: str = Query(..., description="The image URL to proxy"),
):
    """
    Proxy an external image URL to bypass CORS restrictions.
    This endpoint fetches the image from the external URL and serves it
    through the backend, allowing Flutter web apps to display external images.
    """
    if not url or not url.startswith(('http://', 'https://')):
        raise HTTPException(status_code=400, detail="Invalid URL. Must start with http:// or https://")
    
    try:
        # Fetch the image with a timeout
        async with httpx.AsyncClient(timeout=10.0) as client:
            response = await client.get(url, follow_redirects=True)
            response.raise_for_status()
            
            # Get content type from response or default to image
            content_type = response.headers.get('content-type', 'image/jpeg')
            
            # Return the image with proper headers
            return Response(
                content=response.content,
                media_type=content_type,
                headers={
                    'Cache-Control': 'public, max-age=2592000, immutable',
                    'Access-Control-Allow-Origin': '*',
                }
            )
    except httpx.TimeoutException:
        raise HTTPException(status_code=504, detail="Image request timed out")
    except httpx.HTTPStatusError as e:
        raise HTTPException(status_code=e.response.status_code, detail=f"Failed to fetch image: {e}")
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Error proxying image: {str(e)}")


@router.post("/images/upload")
async def upload_image(file: UploadFile = File(...)):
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
    
    # Create storage directory if it doesn't exist
    storage_path = Path(settings.IMAGE_STORAGE_PATH)
    storage_path.mkdir(parents=True, exist_ok=True)
    
    # Generate unique filename
    file_id = str(uuid.uuid4())
    filename = f"{file_id}{file_ext}"
    file_path = storage_path / filename
    
    # Save file
    try:
        with open(file_path, "wb") as f:
            f.write(content)
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Failed to save image: {str(e)}")
    
    # Return the URL to access the image
    # The image will be served via static files at /api/v1/images/files/{filename}
    image_url = f"/api/v1/images/files/{filename}"
    return {"url": image_url, "filename": filename}


@router.get("/images/files/{filename}")
async def get_uploaded_image(filename: str):
    """
    Serve an uploaded image file.
    """
    storage_path = Path(settings.IMAGE_STORAGE_PATH)
    file_path = storage_path / filename
    
    # Security check: prevent directory traversal
    if not file_path.resolve().is_relative_to(storage_path.resolve()):
        raise HTTPException(status_code=403, detail="Access denied")
    
    if not file_path.exists():
        raise HTTPException(status_code=404, detail="Image not found")
    
    return FileResponse(
        file_path,
        media_type="image/jpeg",
        headers={
            "Cache-Control": "public, max-age=2592000, immutable",
        },
    )

