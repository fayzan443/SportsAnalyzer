import hashlib
import secrets
import string
from datetime import datetime, timedelta, timezone
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.security import (
    create_access_token,
    create_refresh_token,
    get_password_hash,
    verify_password,
)
from app.models.role import Role, UserRole
from app.models.subscription import Subscription, SubscriptionPlan
from app.models.user import OTPVerification, PasswordResetToken, RefreshToken, User, UserSportPreference
from app.schemas.auth import AuthResponse, SubscriptionInfo, UserResponse
from app.services.email import send_email


def _generate_otp() -> str:
    return "".join(secrets.choice(string.digits) for _ in range(6))


def _normalize_email(email: str) -> str:
    return email.strip().lower()


def _register_response(message: str, otp: str | None = None, *, email_sent: bool = False) -> dict:
    response: dict = {"message": message, "email_sent": email_sent}
    # In development, always surface OTP in the API/app when SMTP is off or send failed
    if otp and (settings.app_env == "development" or not settings.smtp_host or not email_sent):
        response["dev_otp"] = otp
        response["dev_mode"] = True
    return response


async def _find_user_by_email(db: AsyncSession, email: str) -> User | None:
    normalized = _normalize_email(email)
    result = await db.execute(
        select(User).where(func.lower(User.email) == normalized, User.deleted_at.is_(None))
    )
    return result.scalar_one_or_none()


async def _issue_email_otp(db: AsyncSession, email: str) -> tuple[str, bool]:
    """Create a new email verification OTP and attempt delivery."""
    email = _normalize_email(email)
    otp = _generate_otp()
    db.add(
        OTPVerification(
            email=email,
            otp_code=otp,
            purpose="email_verify",
            expires_at=datetime.now(timezone.utc) + timedelta(minutes=settings.otp_expire_minutes),
        )
    )
    try:
        email_sent = await send_email(email, "Verify your EkkoU account", f"Your verification code is: {otp}")
    except Exception:
        email_sent = False
    return otp, email_sent


async def _assign_default_role(db: AsyncSession, user: User) -> None:
    result = await db.execute(select(Role).where(Role.name == "user"))
    role = result.scalar_one_or_none()
    if role:
        db.add(UserRole(user_id=user.id, role_id=role.id))


async def _build_user_response(db: AsyncSession, user: User) -> UserResponse:
    sub_info = None
    result = await db.execute(
        select(Subscription, SubscriptionPlan)
        .join(SubscriptionPlan, Subscription.plan_id == SubscriptionPlan.id)
        .where(Subscription.user_id == user.id, Subscription.status.in_(["active", "trialing"]))
        .order_by(Subscription.created_at.desc())
        .limit(1)
    )
    row = result.first()
    if row:
        sub, plan = row
        sub_info = SubscriptionInfo(plan=plan.slug, status=sub.status, current_period_end=sub.current_period_end)

    from app.models.role import Role, UserRole

    roles_result = await db.execute(
        select(Role.name)
        .join(UserRole, UserRole.role_id == Role.id)
        .where(UserRole.user_id == user.id)
    )
    roles = [r[0] for r in roles_result.all()]

    prefs_result = await db.execute(
        select(UserSportPreference.sport_id).where(UserSportPreference.user_id == user.id)
    )
    sport_preference_ids = [row[0] for row in prefs_result.all()]

    return UserResponse(
        id=user.id,
        email=user.email,
        name=user.name,
        age=user.age,
        gender=user.gender,
        profile_photo_url=user.profile_photo_url,
        skill_level=user.skill_level,
        email_verified=user.email_verified,
        subscription=sub_info,
        training_goals=user.training_goals or [],
        onboarding_completed=bool(user.onboarding_completed),
        sport_preference_ids=sport_preference_ids,
        roles=roles,
    )


async def _create_auth_response(db: AsyncSession, user: User) -> AuthResponse:
    access = create_access_token(user.id)
    refresh = create_refresh_token(user.id)
    token_hash = hashlib.sha256(refresh.encode()).hexdigest()
    db.add(
        RefreshToken(
            user_id=user.id,
            token_hash=token_hash,
            expires_at=datetime.now(timezone.utc) + timedelta(days=settings.refresh_token_expire_days),
        )
    )
    user_resp = await _build_user_response(db, user)
    return AuthResponse(
        access_token=access,
        refresh_token=refresh,
        expires_in=settings.access_token_expire_minutes * 60,
        user=user_resp,
    )


async def register_user(db: AsyncSession, email: str, password: str, name: str) -> dict:
    email = _normalize_email(email)
    existing = await db.execute(select(User).where(func.lower(User.email) == email, User.deleted_at.is_(None)))
    if existing.scalar_one_or_none():
        return {"error": "Email already registered"}

    user = User(email=email, password_hash=get_password_hash(password), name=name)
    db.add(user)
    await db.flush()
    await _assign_default_role(db, user)

    otp, email_sent = await _issue_email_otp(db, email)
    msg = "Registration successful. Please verify your email with the OTP sent."
    if not email_sent:
        msg = "Registration successful. Check your email for the OTP, or use the code shown below (dev)."
    return _register_response(msg, otp, email_sent=email_sent)


async def resend_otp(db: AsyncSession, email: str) -> dict:
    user = await _find_user_by_email(db, email)
    if not user:
        return {"error": "No account found for this email. Sign up first or check the email spelling."}
    if user.email_verified:
        return {"error": "Email is already verified. Try logging in."}

    otp, email_sent = await _issue_email_otp(db, _normalize_email(email))
    msg = "A new verification code has been sent."
    if not email_sent:
        msg = "Could not send email. Use the verification code shown below."
    return _register_response(msg, otp, email_sent=email_sent)


async def verify_otp(db: AsyncSession, email: str, otp_code: str) -> AuthResponse | dict:
    email = _normalize_email(email)
    result = await db.execute(
        select(OTPVerification)
        .where(
            OTPVerification.email == email,
            OTPVerification.otp_code == otp_code.strip(),
            OTPVerification.purpose == "email_verify",
            OTPVerification.used.is_(False),
            OTPVerification.expires_at > datetime.now(timezone.utc),
        )
        .order_by(OTPVerification.created_at.desc())
        .limit(1)
    )
    otp_record = result.scalar_one_or_none()
    if not otp_record:
        return {"error": "Invalid or expired OTP"}

    otp_record.used = True
    user_result = await db.execute(select(User).where(User.email == email))
    user = user_result.scalar_one_or_none()
    if not user:
        return {"error": "User not found"}
    user.email_verified = True
    return await _create_auth_response(db, user)


async def login_user(db: AsyncSession, email: str, password: str) -> AuthResponse | dict:
    result = await db.execute(
        select(User).where(func.lower(User.email) == _normalize_email(email), User.deleted_at.is_(None))
    )
    user = result.scalar_one_or_none()
    if not user or not user.password_hash or not verify_password(password, user.password_hash):
        return {"error": "Invalid email or password"}
    if not user.email_verified:
        return {"error": "Email not verified"}
    if user.is_suspended:
        return {"error": "Account suspended"}
    return await _create_auth_response(db, user)


async def google_login(db: AsyncSession, id_token_str: str) -> AuthResponse | dict:
    audience = (settings.google_client_id or "").strip()
    if not audience:
        return {"error": "Google Sign-In is not configured on the server"}
    # Allow comma-separated Web + Android client IDs
    audiences = [a.strip() for a in audience.split(",") if a.strip()]
    try:
        from google.auth.transport import requests as google_requests
        from google.oauth2 import id_token

        idinfo = None
        last_error: Exception | None = None
        for aud in audiences:
            try:
                idinfo = id_token.verify_oauth2_token(
                    id_token_str, google_requests.Request(), aud
                )
                break
            except Exception as exc:  # noqa: BLE001 — try next audience
                last_error = exc
        if idinfo is None:
            raise last_error or ValueError("token verification failed")
    except Exception:
        return {"error": "Invalid Google token"}

    email = idinfo.get("email")
    if not email:
        return {"error": "Email not provided by Google"}

    result = await db.execute(select(User).where(User.email == email, User.deleted_at.is_(None)))
    user = result.scalar_one_or_none()
    if not user:
        user = User(
            email=email,
            name=idinfo.get("name"),
            email_verified=True,
            oauth_provider="google",
            oauth_provider_id=idinfo.get("sub"),
        )
        db.add(user)
        await db.flush()
        await _assign_default_role(db, user)
    if user.is_suspended:
        return {"error": "Account suspended"}
    return await _create_auth_response(db, user)


async def apple_login(db: AsyncSession, id_token_str: str) -> AuthResponse | dict:
    if not settings.apple_client_id:
        return {"error": "Apple Sign-In not configured"}
    try:
        import httpx
        from jose import jwt
        from jose.exceptions import JWTError

        header = jwt.get_unverified_header(id_token_str)
        kid = header.get("kid")
        if not kid:
            return {"error": "Invalid Apple token"}

        async with httpx.AsyncClient(timeout=10.0) as client:
            jwks_resp = await client.get("https://appleid.apple.com/auth/keys")
            jwks_resp.raise_for_status()
            jwks = jwks_resp.json()

        key = next((k for k in jwks.get("keys", []) if k.get("kid") == kid), None)
        if not key:
            return {"error": "Apple signing key not found"}

        claims = jwt.decode(
            id_token_str,
            key,
            algorithms=[header.get("alg", "RS256")],
            audience=settings.apple_client_id,
            issuer="https://appleid.apple.com",
            options={"verify_at_hash": False},
        )
    except JWTError:
        return {"error": "Invalid Apple token"}
    except Exception:
        return {"error": "Apple Sign-In verification failed"}

    apple_sub = claims.get("sub")
    if not apple_sub:
        return {"error": "Invalid Apple token subject"}

    email = claims.get("email")
    result = await db.execute(
        select(User).where(User.oauth_provider == "apple", User.oauth_provider_id == apple_sub, User.deleted_at.is_(None))
    )
    user = result.scalar_one_or_none()
    if not user and email:
        result = await db.execute(select(User).where(User.email == email, User.deleted_at.is_(None)))
        user = result.scalar_one_or_none()
        if user:
            user.oauth_provider = "apple"
            user.oauth_provider_id = apple_sub
            user.email_verified = True
    if not user:
        if not email:
            return {"error": "Apple did not provide an email. Sign in again and share email."}
        user = User(
            email=email,
            name=email.split("@")[0],
            email_verified=True,
            oauth_provider="apple",
            oauth_provider_id=apple_sub,
        )
        db.add(user)
        await db.flush()
        await _assign_default_role(db, user)
    if user.is_suspended:
        return {"error": "Account suspended"}
    return await _create_auth_response(db, user)


async def forgot_password(db: AsyncSession, email: str) -> dict:
    result = await db.execute(select(User).where(User.email == email, User.deleted_at.is_(None)))
    user = result.scalar_one_or_none()
    if user:
        token = secrets.token_urlsafe(32)
        db.add(
            PasswordResetToken(
                user_id=user.id,
                token=token,
                expires_at=datetime.now(timezone.utc) + timedelta(minutes=settings.password_reset_expire_minutes),
            )
        )
        reset_url = f"{settings.admin_url}/reset-password?token={token}"
        await send_email(email, "Reset your password", f"Click to reset: {reset_url}")
    return {"message": "If the email exists, a reset link has been sent."}


async def reset_password(db: AsyncSession, token: str, new_password: str) -> dict:
    result = await db.execute(
        select(PasswordResetToken).where(
            PasswordResetToken.token == token,
            PasswordResetToken.used.is_(False),
            PasswordResetToken.expires_at > datetime.now(timezone.utc),
        )
    )
    reset = result.scalar_one_or_none()
    if not reset:
        return {"error": "Invalid or expired reset token"}
    reset.used = True
    user_result = await db.execute(select(User).where(User.id == reset.user_id))
    user = user_result.scalar_one()
    user.password_hash = get_password_hash(new_password)
    return {"message": "Password reset successful"}


async def refresh_tokens(db: AsyncSession, refresh_token: str) -> AuthResponse | dict:
    token_hash = hashlib.sha256(refresh_token.encode()).hexdigest()
    result = await db.execute(
        select(RefreshToken).where(
            RefreshToken.token_hash == token_hash,
            RefreshToken.revoked.is_(False),
            RefreshToken.expires_at > datetime.now(timezone.utc),
        )
    )
    stored = result.scalar_one_or_none()
    if not stored:
        return {"error": "Invalid refresh token"}
    stored.revoked = True
    user_result = await db.execute(select(User).where(User.id == stored.user_id))
    user = user_result.scalar_one()
    return await _create_auth_response(db, user)


async def logout_user(db: AsyncSession, refresh_token: str) -> dict:
    token_hash = hashlib.sha256(refresh_token.encode()).hexdigest()
    result = await db.execute(select(RefreshToken).where(RefreshToken.token_hash == token_hash))
    stored = result.scalar_one_or_none()
    if stored:
        stored.revoked = True
    return {"message": "Logged out successfully"}
