"""Rate limiting for API endpoints — Redis when available, in-memory fallback."""

from __future__ import annotations

import logging
import time
from collections import defaultdict
from threading import Lock

from fastapi import HTTPException, Request
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.config import settings

logger = logging.getLogger(__name__)

_lock = Lock()
_buckets: dict[str, list[float]] = defaultdict(list)
_redis_client = None
_redis_checked = False

# path prefix -> (max_requests, window_seconds)
LIMITS: dict[str, tuple[int, int]] = {
    "/v1/auth/login": (20, 60),
    "/v1/auth/register": (10, 60),
    "/v1/auth/forgot-password": (5, 60),
    "/v1/auth/resend-otp": (5, 60),
    "/v1/videos/presign": (30, 60),
    "/v1/analyses": (40, 60),
}


def _get_redis():
    global _redis_client, _redis_checked
    if _redis_checked:
        return _redis_client
    _redis_checked = True
    try:
        import redis

        client = redis.Redis.from_url(settings.redis_url, decode_responses=True, socket_connect_timeout=0.5)
        client.ping()
        _redis_client = client
        logger.info("Rate limiter using Redis at %s", settings.redis_url)
    except Exception as exc:
        _redis_client = None
        logger.warning("Rate limiter Redis unavailable (%s) — using in-memory fallback", exc)
    return _redis_client


def _client_key(request: Request) -> str:
    forwarded = request.headers.get("x-forwarded-for")
    ip = forwarded.split(",")[0].strip() if forwarded else (request.client.host if request.client else "unknown")
    return ip


def _check_limit_memory(bucket_key: str, max_req: int, window: int) -> None:
    now = time.time()
    with _lock:
        hits = _buckets[bucket_key]
        _buckets[bucket_key] = [t for t in hits if now - t < window]
        if len(_buckets[bucket_key]) >= max_req:
            raise HTTPException(status_code=429, detail="Too many requests. Please try again shortly.")
        _buckets[bucket_key].append(now)


def _check_limit_redis(r, bucket_key: str, max_req: int, window: int) -> None:
    key = f"rl:{bucket_key}"
    count = r.incr(key)
    if count == 1:
        r.expire(key, window)
    if count > max_req:
        raise HTTPException(status_code=429, detail="Too many requests. Please try again shortly.")


def _check_limit(key: str, path: str) -> None:
    rule = None
    for prefix, limit in LIMITS.items():
        if path.startswith(prefix):
            rule = limit
            break
    if not rule:
        return
    max_req, window = rule
    bucket_key = f"{key}:{path.split('?')[0]}"
    r = _get_redis()
    if r is not None:
        try:
            _check_limit_redis(r, bucket_key, max_req, window)
            return
        except HTTPException:
            raise
        except Exception as exc:
            logger.warning("Redis rate limit failed (%s) — falling back to memory", exc)
    _check_limit_memory(bucket_key, max_req, window)


class RateLimitMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        if request.method in ("POST", "PUT", "PATCH") and settings.app_env != "test":
            _check_limit(_client_key(request), request.url.path)
        return await call_next(request)
