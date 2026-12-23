from datetime import datetime

from app.services.storage import storage_service
from app.services.video_processor import ensure_processed_paths


def playback_s3_key(s3_key: str) -> str:
    """Prefer transcoded 720p file for playback when available."""
    _, transcoded, _ = ensure_processed_paths(s3_key)
    if transcoded.exists() and transcoded.stat().st_size > 0:
        return storage_service.to_storage_key(transcoded)
    return s3_key


def media_url(relative_key: str | None) -> str | None:
    if not relative_key:
        return None
    return storage_service.get_presigned_download_url(relative_key)


def video_to_dict(
    video,
    *,
    video_type: str,
) -> dict:
    playback_key = playback_s3_key(video.s3_key) if video.status == "ready" else None
    thumb_key = video.thumbnail_url
    return {
        "id": video.id,
        "video_type": video_type,
        "s3_key": video.s3_key,
        "original_filename": getattr(video, "original_filename", None),
        "thumbnail_url": media_url(thumb_key) if thumb_key else None,
        "stream_url": media_url(playback_key) if playback_key else None,
        "status": video.status,
        "duration_seconds": video.duration_seconds,
        "processing_error": video.processing_error,
        "created_at": video.created_at,
    }
