"""Short-lived HMAC tokens for local media URLs (video players cannot send Bearer headers)."""

from __future__ import annotations

import hashlib
import hmac
import time
from urllib.parse import quote, urlencode

from app.core.config import settings


def _secret() -> bytes:
    return (settings.jwt_secret_key or settings.secret_key or "dev").encode("utf-8")


def sign_media_token(s3_key: str, *, expires_in: int = 3600) -> str:
    exp = int(time.time()) + max(60, expires_in)
    payload = f"{s3_key}|{exp}"
    sig = hmac.new(_secret(), payload.encode("utf-8"), hashlib.sha256).hexdigest()
    return f"{exp}.{sig}"


def verify_media_token(s3_key: str, token: str | None) -> bool:
    if not token or "." not in token:
        return False
    exp_s, sig = token.split(".", 1)
    try:
        exp = int(exp_s)
    except ValueError:
        return False
    if exp < int(time.time()):
        return False
    payload = f"{s3_key}|{exp}"
    expected = hmac.new(_secret(), payload.encode("utf-8"), hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, sig)


def append_media_token(url: str, s3_key: str, *, expires_in: int = 3600) -> str:
    token = sign_media_token(s3_key, expires_in=expires_in)
    sep = "&" if "?" in url else "?"
    return f"{url}{sep}{urlencode({'token': token})}"
