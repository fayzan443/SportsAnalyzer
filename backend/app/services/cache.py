"""Lightweight Redis cache helpers for catalog endpoints and queue caps."""

from __future__ import annotations

import json
from typing import Any

from app.core.config import settings

_redis = None


def _client():
    global _redis
    if _redis is not None:
        return _redis
    try:
        import redis

        _redis = redis.Redis.from_url(settings.redis_url, decode_responses=True, socket_connect_timeout=0.5)
        _redis.ping()
        return _redis
    except Exception:
        _redis = False  # type: ignore[assignment]
        return None


def cache_get(key: str) -> Any | None:
    client = _client()
    if not client:
        return None
    try:
        raw = client.get(key)
        if raw is None:
            return None
        return json.loads(raw)
    except Exception:
        return None


def cache_set(key: str, value: Any, ttl_seconds: int = 300) -> None:
    client = _client()
    if not client:
        return
    try:
        client.setex(key, ttl_seconds, json.dumps(value, default=str))
    except Exception:
        return


def cache_delete_prefix(prefix: str) -> None:
    client = _client()
    if not client:
        return
    try:
        for key in client.scan_iter(match=f"{prefix}*"):
            client.delete(key)
    except Exception:
        return


def count_inflight_analyses() -> int:
    """Best-effort count of queued/processing analyses for backpressure."""
    client = _client()
    if not client:
        return 0
    try:
        raw = client.get("ekkou:inflight_analyses")
        return int(raw or 0)
    except Exception:
        return 0


def bump_inflight(delta: int = 1) -> int:
    client = _client()
    if not client:
        return 0
    try:
        val = client.incrby("ekkou:inflight_analyses", delta)
        if val < 0:
            client.set("ekkou:inflight_analyses", 0)
            return 0
        return int(val)
    except Exception:
        return 0
