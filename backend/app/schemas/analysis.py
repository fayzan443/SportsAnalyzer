from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, Field, model_validator


class KeyframeSide(BaseModel):
    """Shared movement phases marked on one clip (seconds)."""

    start: float = Field(..., ge=0)
    end: float = Field(..., ge=0)
    impact: float | None = Field(default=None, ge=0)

    @model_validator(mode="after")
    def ordered_times(self) -> "KeyframeSide":
        if self.end <= self.start:
            raise ValueError("end must be greater than start")
        if self.impact is not None and not (self.start < self.impact < self.end):
            raise ValueError("impact must be strictly between start and end")
        return self


class AnalysisKeyframes(BaseModel):
    user: KeyframeSide
    reference: KeyframeSide


class SubmitAnalysisRequest(BaseModel):
    mode: str = Field(default="custom", pattern="^(library|custom)$")
    user_video_id: UUID
    reference_video_id: UUID | None = None
    comparison_video_id: UUID | None = None
    sport_id: UUID
    skill_id: UUID
    keyframes: AnalysisKeyframes | None = None


class ReanalyzeRequest(BaseModel):
    mode: str = Field(default="library", pattern="^(library|custom)$")
    reference_video_id: UUID | None = None
    comparison_video_id: UUID | None = None
    keyframes: AnalysisKeyframes | None = None


class AnalysisResponse(BaseModel):
    id: UUID
    mode: str
    status: str
    progress: int = 0
    queue_position: int | None = None
    error_message: str | None = None
    processing_started_at: datetime | None = None
    processing_completed_at: datetime | None = None
    created_at: datetime
    report_id: UUID | None = None

    model_config = {"from_attributes": True}


class ReportResponse(BaseModel):
    id: UUID
    analysis_id: UUID
    overall_score: float | None
    ekko_score: float | None = None
    similarity_score: float | None
    footwork_score: float | None
    timing_score: float | None
    balance_score: float | None
    body_alignment_score: float | None
    technique_score: float | None
    motion_quality_score: float | None
    strengths: list | dict | None = None
    weaknesses: list | dict | None = None
    improvement_areas: list | dict | None = None
    practice_recommendations: list | dict | None = None
    training_drills: list | dict | None = None
    weekly_plan: list | dict | None = None
    frame_markers: dict | None = None
    created_at: datetime

    model_config = {"from_attributes": True}
