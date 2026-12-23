from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, Field


class UserUpdateRequest(BaseModel):
    name: str | None = Field(None, max_length=100)
    age: int | None = Field(None, ge=5, le=120)
    gender: str | None = None
    skill_level: str | None = None
    timezone: str | None = None
    locale: str | None = None
    sport_preference_ids: list[UUID] | None = None
    training_goals: list[str] | None = None
    onboarding_completed: bool | None = None


class ChangePasswordRequest(BaseModel):
    current_password: str = Field(min_length=8, max_length=128)
    new_password: str = Field(min_length=8, max_length=128)


class ReportSummary(BaseModel):
    id: UUID
    overall_score: float | None
    sport_name: str | None = None
    skill_name: str | None = None
    created_at: datetime

    model_config = {"from_attributes": True}


class DashboardResponse(BaseModel):
    welcome_message: str
    performance_summary: dict
    latest_reports: list[ReportSummary]
    ai_recommendation: str
    subscription_status: dict
    progress_indicators: dict
    badges: list[dict] = []
    recommended_drills: list[dict] = []
    practice_reminder: dict | None = None


class ProgressResponse(BaseModel):
    weekly_improvement: dict
    monthly_improvement: dict
    skill_progression: list[dict]
    training_consistency: dict
    skill_trends: list[dict] = []
    badges: list[dict] = []
    practice_reminder: dict | None = None
    weekly_goal_target: int = 3
    weekly_goal_percent: int = 0
