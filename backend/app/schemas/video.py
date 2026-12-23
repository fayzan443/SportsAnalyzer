from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, Field


class PresignRequest(BaseModel):
    filename: str
    content_type: str
    video_type: str = Field(pattern="^(user|comparison|profile)$")
    sport_id: UUID | None = None
    skill_id: UUID | None = None


class PresignResponse(BaseModel):
    upload_url: str
    s3_key: str
    video_id: UUID | None = None
    expires_in: int = 900


class RegisterVideoRequest(BaseModel):
    s3_key: str
    original_filename: str | None = None
    mime_type: str | None = None
    sport_id: UUID | None = None
    skill_id: UUID | None = None
    duration_seconds: float | None = None
    file_size_bytes: int | None = None


class VideoResponse(BaseModel):
    id: UUID
    video_type: str = "user"
    s3_key: str
    original_filename: str | None = None
    thumbnail_url: str | None = None
    stream_url: str | None = None
    status: str
    duration_seconds: float | None = None
    processing_error: str | None = None
    created_at: datetime | None = None

    model_config = {"from_attributes": True}
