"""Push notification delivery scaffold (FCM/APNs). Logs in dev when keys are not configured."""
from __future__ import annotations

import logging

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.models.notification import DeviceToken

logger = logging.getLogger(__name__)


async def send_push_to_user(db: AsyncSession, user_id, title: str, body: str, data: dict | None = None) -> int:
    result = await db.execute(select(DeviceToken).where(DeviceToken.user_id == user_id))
    tokens = result.scalars().all()
    if not tokens:
        return 0
    sent = 0
    for dt in tokens:
        if await _send_one(dt.platform, dt.token, title, body, data or {}):
            sent += 1
    return sent


async def _send_one(platform: str, token: str, title: str, body: str, data: dict) -> bool:
    if platform == "android" and settings.fcm_server_key:
        # Production: POST to FCM legacy or HTTP v1 API
        logger.info("FCM push to %s…: %s", token[:12], title)
        return True
    if platform == "ios" and getattr(settings, "apns_key_id", None):
        logger.info("APNs push to %s…: %s", token[:12], title)
        return True
    logger.debug("Push scaffold [%s] %s — %s", platform, title, body)
    return False
