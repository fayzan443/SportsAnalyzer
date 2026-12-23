from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.schemas.auth import (
    AuthResponse,
    ForgotPasswordRequest,
    LoginRequest,
    OAuthRequest,
    RefreshTokenRequest,
    RegisterRequest,
    ResendOTPRequest,
    ResetPasswordRequest,
    VerifyOTPRequest,
)
from app.services import auth_service

router = APIRouter(prefix="/auth", tags=["Authentication"])


@router.post("/register")
async def register(body: RegisterRequest, db: AsyncSession = Depends(get_db)):
    result = await auth_service.register_user(db, body.email, body.password, body.name)
    if "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    return result


@router.post("/verify-otp", response_model=AuthResponse)
async def verify_otp(body: VerifyOTPRequest, db: AsyncSession = Depends(get_db)):
    result = await auth_service.verify_otp(db, body.email, body.otp_code)
    if isinstance(result, dict) and "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    return result


@router.post("/resend-otp")
async def resend_otp(body: ResendOTPRequest, db: AsyncSession = Depends(get_db)):
    result = await auth_service.resend_otp(db, body.email)
    if "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    return result


@router.post("/login", response_model=AuthResponse)
async def login(body: LoginRequest, db: AsyncSession = Depends(get_db)):
    result = await auth_service.login_user(db, body.email, body.password)
    if isinstance(result, dict) and "error" in result:
        raise HTTPException(status_code=401, detail=result["error"])
    return result


@router.post("/google", response_model=AuthResponse)
async def google_auth(body: OAuthRequest, db: AsyncSession = Depends(get_db)):
    result = await auth_service.google_login(db, body.id_token)
    if isinstance(result, dict) and "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    return result


@router.post("/apple", response_model=AuthResponse)
async def apple_auth(body: OAuthRequest, db: AsyncSession = Depends(get_db)):
    result = await auth_service.apple_login(db, body.id_token)
    if isinstance(result, dict) and "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    return result


@router.post("/forgot-password")
async def forgot_password(body: ForgotPasswordRequest, db: AsyncSession = Depends(get_db)):
    return await auth_service.forgot_password(db, body.email)


@router.post("/reset-password")
async def reset_password(body: ResetPasswordRequest, db: AsyncSession = Depends(get_db)):
    result = await auth_service.reset_password(db, body.token, body.new_password)
    if "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    return result


@router.post("/refresh", response_model=AuthResponse)
async def refresh(body: RefreshTokenRequest, db: AsyncSession = Depends(get_db)):
    result = await auth_service.refresh_tokens(db, body.refresh_token)
    if isinstance(result, dict) and "error" in result:
        raise HTTPException(status_code=401, detail=result["error"])
    return result


@router.post("/logout")
async def logout(body: RefreshTokenRequest, db: AsyncSession = Depends(get_db)):
    return await auth_service.logout_user(db, body.refresh_token)
