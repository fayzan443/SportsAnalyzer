import uuid
from datetime import datetime

from sqlalchemy import BigInteger, DateTime, Float, ForeignKey, Integer, JSON, String, Text, Uuid, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.database import Base


class UserVideo(Base):
    __tablename__ = "user_videos"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id"), nullable=False)
    sport_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, ForeignKey("sports.id"))
    skill_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, ForeignKey("skills.id"))
    s3_key: Mapped[str] = mapped_column(Text, nullable=False)
    thumbnail_url: Mapped[str | None] = mapped_column(Text)
    original_filename: Mapped[str | None] = mapped_column(String(255))
    mime_type: Mapped[str | None] = mapped_column(String(50))
    duration_seconds: Mapped[float | None] = mapped_column(Float)
    file_size_bytes: Mapped[int | None] = mapped_column(BigInteger)
    status: Mapped[str] = mapped_column(String(20), default="uploading")
    processing_error: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    analyses: Mapped[list["AIAnalysis"]] = relationship(back_populates="user_video")


class ComparisonVideo(Base):
    __tablename__ = "comparison_videos"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id"), nullable=False)
    sport_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, ForeignKey("sports.id"))
    skill_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, ForeignKey("skills.id"))
    comparison_type: Mapped[str] = mapped_column(String(20), default="custom")
    s3_key: Mapped[str] = mapped_column(Text, nullable=False)
    thumbnail_url: Mapped[str | None] = mapped_column(Text)
    duration_seconds: Mapped[float | None] = mapped_column(Float)
    file_size_bytes: Mapped[int | None] = mapped_column(BigInteger)
    status: Mapped[str] = mapped_column(String(20), default="uploading")
    processing_error: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    analyses: Mapped[list["AIAnalysis"]] = relationship(back_populates="comparison_video")


class AIAnalysis(Base):
    __tablename__ = "ai_analyses"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id"), nullable=False)
    mode: Mapped[str] = mapped_column(String(20), nullable=False)
    user_video_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("user_videos.id"), nullable=False)
    reference_video_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, ForeignKey("professional_videos.id"))
    comparison_video_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, ForeignKey("comparison_videos.id"))
    sport_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("sports.id"), nullable=False)
    skill_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("skills.id"), nullable=False)
    status: Mapped[str] = mapped_column(String(30), default="queued")
    progress: Mapped[int] = mapped_column(Integer, default=0)
    queue_position: Mapped[int | None] = mapped_column()
    error_message: Mapped[str | None] = mapped_column(Text)
    processing_started_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    processing_completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    worker_version: Mapped[str | None] = mapped_column(String(20))
    keyframes: Mapped[dict | None] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    user_video: Mapped["UserVideo"] = relationship(back_populates="analyses")
    comparison_video: Mapped["ComparisonVideo | None"] = relationship(back_populates="analyses")
    report: Mapped["AIReport | None"] = relationship(back_populates="analysis", uselist=False)


class AIReport(Base):
    __tablename__ = "ai_reports"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    analysis_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("ai_analyses.id"), unique=True)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id"), nullable=False)
    overall_score: Mapped[float | None] = mapped_column(Float)
    similarity_score: Mapped[float | None] = mapped_column(Float)
    footwork_score: Mapped[float | None] = mapped_column(Float)
    timing_score: Mapped[float | None] = mapped_column(Float)
    balance_score: Mapped[float | None] = mapped_column(Float)
    body_alignment_score: Mapped[float | None] = mapped_column(Float)
    technique_score: Mapped[float | None] = mapped_column(Float)
    motion_quality_score: Mapped[float | None] = mapped_column(Float)
    strengths: Mapped[dict | None] = mapped_column(JSON)
    weaknesses: Mapped[dict | None] = mapped_column(JSON)
    improvement_areas: Mapped[dict | None] = mapped_column(JSON)
    practice_recommendations: Mapped[dict | None] = mapped_column(JSON)
    training_drills: Mapped[dict | None] = mapped_column(JSON)
    weekly_plan: Mapped[dict | None] = mapped_column(JSON)
    pose_data_s3_key: Mapped[str | None] = mapped_column(Text)
    frame_markers: Mapped[dict | None] = mapped_column(JSON)
    ai_model_version: Mapped[str | None] = mapped_column(String(20))
    gpt_prompt_version: Mapped[str | None] = mapped_column(String(20))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    analysis: Mapped["AIAnalysis"] = relationship(back_populates="report")
