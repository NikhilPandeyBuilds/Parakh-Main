"""
Project PARAKH — Authenticated Storage Download Router

Serves stored inspection/evidence files cleanly when local/persistent-volume
storage is configured, or redirects/streams from S3/MinIO.
"""

from __future__ import annotations

import mimetypes
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.responses import Response

from app.api.deps import get_current_inspector
from app.config import get_settings
from app.storage import get_storage_backend

router = APIRouter(prefix="/storage", tags=["Storage"])


@router.get("/download", dependencies=[Depends(get_current_inspector)])
async def download_stored_file(
    path: str = Query(..., min_length=1, description="Relative storage object path"),
):
    """Download a stored file safely with path-traversal validation."""
    clean_rel = path.lstrip("/").replace("\\", "/")
    if ".." in Path(clean_rel).parts:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid storage path")

    settings = get_settings()
    if settings.storage_provider == "local":
        base_dir = Path(settings.local_storage_path).resolve()
        target = (base_dir / clean_rel).resolve()
        if not str(target).startswith(str(base_dir)):
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid storage path")

    storage = get_storage_backend()
    try:
        content = await storage.download_file(clean_rel)
    except FileNotFoundError as exc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="File not found") from exc

    media_type, _ = mimetypes.guess_type(clean_rel)
    return Response(content=content, media_type=media_type or "application/octet-stream")
