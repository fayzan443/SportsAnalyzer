from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, EmailStr, Field


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    expires_in: int
    token_type: str = "bearer"


class RegisterRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    name: str = Field(min_length=1, max_length=100)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class VerifyOTPRequest(BaseModel):
    email: EmailStr
    otp_code: str = Field(min_length=6, max_length=6)


class ResendOTPRequest(BaseModel):
    email: EmailStr


class OAuthRequest(BaseModel):
    id_token: str
    provider: str = "google"


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ResetPasswordRequest(BaseModel):
    token: str
    new_password: str = Field(min_length=8, max_length=128)


class RefreshTokenRequest(BaseModel):
    refresh_token: str


class SubscriptionInfo(BaseModel):
    plan: str | None = None
    status: str | None = None
    current_period_end: datetime | None = None


class UserResponse(BaseModel):
    id: UUID
    email: str
    name: str | None = None
    age: int | None = None
    gender: str | None = None
    profile_photo_url: str | None = None
    skill_level: str | None = None
    email_verified: bool = False
    subscription: SubscriptionInfo | None = None
    training_goals: list[str] | None = None
    onboarding_completed: bool = False
    sport_preference_ids: list[UUID] = []
    roles: list[str] = []

    model_config = {"from_attributes": True}


class AuthResponse(TokenResponse):
    user: UserResponse
