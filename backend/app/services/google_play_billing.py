"""Google Play one-time purchase verification and activation."""

from __future__ import annotations

from datetime import datetime, timezone

import httpx
from google.auth.transport.requests import Request as GoogleAuthRequest
from google.oauth2 import service_account
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.models.subscription import Payment, Subscription, SubscriptionPlan
from app.models.user import User
from app.services.stripe_service import DEFAULT_PLAN_SLUG, get_user_subscription

ANDROID_PUBLISHER_SCOPE = "https://www.googleapis.com/auth/androidpublisher"


def _credentials():
    path = settings.google_play_service_account_file
    if not path:
        return None
    return service_account.Credentials.from_service_account_file(path, scopes=[ANDROID_PUBLISHER_SCOPE])


async def verify_google_product(product_id: str, purchase_token: str) -> dict:
    """Verify a one-time in-app product purchase token with Google Play Developer API."""
    creds = _credentials()
    if not creds:
        return {"error": "Google Play billing is not configured on the server"}

    creds.refresh(GoogleAuthRequest())
    package = settings.google_play_package_name
    url = (
        "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/"
        f"{package}/purchases/products/{product_id}/tokens/{purchase_token}"
    )
    async with httpx.AsyncClient(timeout=30.0) as client:
        resp = await client.get(url, headers={"Authorization": f"Bearer {creds.token}"})

    if resp.status_code != 200:
        detail = resp.text[:500]
        return {"error": f"Google Play verification failed ({resp.status_code}): {detail}"}

    data = resp.json()
    purchase_state = data.get("purchaseState")
    # 0 = purchased, 1 = canceled, 2 = pending
    if purchase_state != 0:
        return {"error": "Purchase not completed or was canceled"}

    return {
        "order_id": data.get("orderId"),
        "raw": data,
    }


async def activate_google_purchase(
    db: AsyncSession,
    user: User,
    plan_slug: str,
    product_id: str,
    purchase_token: str,
) -> dict:
    verified = await verify_google_product(product_id, purchase_token)
    if "error" in verified:
        return verified

    result = await db.execute(select(SubscriptionPlan).where(SubscriptionPlan.slug == plan_slug))
    plan = result.scalar_one_or_none()
    if not plan:
        return {"error": "Plan not found"}

    order_id = verified.get("order_id")

    existing = await get_user_subscription(db, user.id)
    if existing:
        existing.google_purchase_token = purchase_token
        existing.google_order_id = order_id
        existing.status = "active"
        existing.current_period_end = None
        await db.flush()
        return {
            "status": "active",
            "plan": plan.slug,
            "order_id": order_id,
            "billing_type": "lifetime",
            "restored": True,
        }

    sub = Subscription(
        user_id=user.id,
        plan_id=plan.id,
        status="active",
        google_purchase_token=purchase_token,
        google_order_id=order_id,
        current_period_start=datetime.now(timezone.utc),
        current_period_end=None,
    )
    db.add(sub)
    amount = plan.price_one_time_cents or plan.price_monthly_cents or 500
    db.add(
        Payment(
            user_id=user.id,
            amount_cents=amount,
            status="succeeded",
            payment_method="google_play",
        )
    )
    await db.flush()
    return {
        "status": "active",
        "plan": plan.slug,
        "order_id": order_id,
        "amount_cents": amount,
        "billing_type": "lifetime",
    }


# Backwards-compatible aliases for existing imports/endpoints.
verify_google_subscription = verify_google_product
activate_google_subscription = activate_google_purchase
