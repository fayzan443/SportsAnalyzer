from datetime import datetime, timezone
from uuid import UUID

import stripe
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.models.subscription import Payment, Subscription, SubscriptionPlan
from app.models.user import User

stripe.api_key = settings.stripe_secret_key

DEFAULT_PLAN_SLUG = "ekkou_pro"


async def get_active_plans(db: AsyncSession) -> list[SubscriptionPlan]:
    result = await db.execute(
        select(SubscriptionPlan).where(SubscriptionPlan.is_active.is_(True)).order_by(SubscriptionPlan.sort_order)
    )
    return list(result.scalars().all())


async def get_user_subscription(db: AsyncSession, user_id: UUID) -> Subscription | None:
    result = await db.execute(
        select(Subscription)
        .where(Subscription.user_id == user_id, Subscription.status.in_(["active", "trialing"]))
        .order_by(Subscription.created_at.desc())
        .limit(1)
    )
    return result.scalar_one_or_none()


async def check_analysis_limit(db: AsyncSession, user: User) -> tuple[bool, str]:
    sub = await get_user_subscription(db, user.id)
    if not sub:
        return False, "Subscription required. Subscribe to EkkoU Pro to run video comparisons."
    plan_result = await db.execute(select(SubscriptionPlan).where(SubscriptionPlan.id == sub.plan_id))
    plan = plan_result.scalar_one_or_none()
    if not plan:
        return False, "Subscription plan not found."
    limits = plan.limits or {}
    max_analyses = limits.get("analyses_per_month", 0)
    if max_analyses == -1:
        return True, ""

    from app.models.video import AIAnalysis

    period_start = sub.current_period_start or sub.created_at
    used_result = await db.execute(
        select(AIAnalysis)
        .where(
            AIAnalysis.user_id == user.id,
            AIAnalysis.status == "completed",
            AIAnalysis.created_at >= period_start,
        )
    )
    used_count = len(used_result.scalars().all())
    sub.analyses_used = used_count
    if used_count >= max_analyses:
        return False, f"Analysis limit reached ({max_analyses}/month). Resets at period end."
    return True, ""


async def increment_analyses_used(db: AsyncSession, user_id: UUID) -> None:
    sub = await get_user_subscription(db, user_id)
    if sub:
        sub.analyses_used += 1


async def get_default_plan(db: AsyncSession) -> SubscriptionPlan | None:
    result = await db.execute(
        select(SubscriptionPlan).where(SubscriptionPlan.slug == DEFAULT_PLAN_SLUG, SubscriptionPlan.is_active.is_(True))
    )
    plan = result.scalar_one_or_none()
    if plan:
        return plan
    result = await db.execute(select(SubscriptionPlan).where(SubscriptionPlan.is_active.is_(True)).limit(1))
    return result.scalar_one_or_none()


async def activate_local_subscription(db: AsyncSession, user: User, plan_slug: str = DEFAULT_PLAN_SLUG) -> dict:
    """Activate subscription without Stripe (local dev / manual billing)."""
    result = await db.execute(select(SubscriptionPlan).where(SubscriptionPlan.slug == plan_slug))
    plan = result.scalar_one_or_none()
    if not plan:
        return {"error": "Plan not found"}

    existing = await get_user_subscription(db, user.id)
    if existing:
        return {"status": "already_active", "plan": plan.slug}

    sub = Subscription(
        user_id=user.id,
        plan_id=plan.id,
        status="active",
        current_period_start=datetime.now(timezone.utc),
    )
    db.add(sub)
    amount = plan.price_one_time_cents or plan.price_monthly_cents or 500
    db.add(Payment(
        user_id=user.id,
        amount_cents=amount,
        status="succeeded",
        payment_method="local",
    ))
    await db.flush()
    return {"status": "active", "plan": plan.slug, "amount_cents": amount}


async def create_checkout_session(
    db: AsyncSession, user: User, plan_slug: str = DEFAULT_PLAN_SLUG, billing_cycle: str = "monthly"
) -> dict:
    if not settings.stripe_secret_key:
        return await activate_local_subscription(db, user, plan_slug)

    result = await db.execute(select(SubscriptionPlan).where(SubscriptionPlan.slug == plan_slug))
    plan = result.scalar_one_or_none()
    if not plan:
        return {"error": "Plan not found"}

    if billing_cycle == "yearly" and plan.stripe_price_id_yearly:
        price_id = plan.stripe_price_id_yearly
    elif billing_cycle == "one_time" and plan.stripe_price_id_one_time:
        price_id = plan.stripe_price_id_one_time
    else:
        price_id = plan.stripe_price_id_monthly

    if not price_id:
        return {"error": "Stripe price not configured for this plan"}

    if not user.stripe_customer_id:
        customer = stripe.Customer.create(email=user.email, name=user.name or user.email)
        user.stripe_customer_id = customer.id

    mode = "payment" if billing_cycle == "one_time" else "subscription"
    session = stripe.checkout.Session.create(
        customer=user.stripe_customer_id,
        payment_method_types=["card"],
        line_items=[{"price": price_id, "quantity": 1}],
        mode=mode,
        success_url=f"{settings.admin_url}/subscription/success?session_id={{CHECKOUT_SESSION_ID}}",
        cancel_url=f"{settings.admin_url}/subscription/cancel",
        metadata={"user_id": str(user.id), "plan_id": str(plan.id)},
    )
    return {"checkout_url": session.url, "session_id": session.id}


async def create_portal_session(user: User) -> dict:
    if not user.stripe_customer_id:
        return {"error": "No billing account found"}
    session = stripe.billing_portal.Session.create(
        customer=user.stripe_customer_id,
        return_url=f"{settings.admin_url}/subscription",
    )
    return {"portal_url": session.url}


async def handle_stripe_webhook(db: AsyncSession, payload: bytes, sig_header: str) -> dict:
    if not settings.stripe_webhook_secret:
        return {"error": "Webhook secret not configured"}
    try:
        event = stripe.Webhook.construct_event(payload, sig_header, settings.stripe_webhook_secret)
    except Exception as exc:
        return {"error": str(exc)}

    if event["type"] == "checkout.session.completed":
        session = event["data"]["object"]
        user_id = session["metadata"].get("user_id")
        plan_id = session["metadata"].get("plan_id")
        if user_id and plan_id:
            from uuid import UUID as PyUUID

            sub = Subscription(
                user_id=PyUUID(user_id),
                plan_id=PyUUID(plan_id),
                status="active",
                stripe_subscription_id=session.get("subscription"),
            )
            db.add(sub)
            db.add(
                Payment(
                    user_id=PyUUID(user_id),
                    stripe_checkout_session_id=session["id"],
                    amount_cents=session.get("amount_total", 0),
                    status="succeeded",
                )
            )
    elif event["type"] == "customer.subscription.updated":
        sub_data = event["data"]["object"]
        result = await db.execute(
            select(Subscription).where(Subscription.stripe_subscription_id == sub_data["id"])
        )
        sub = result.scalar_one_or_none()
        if sub:
            sub.status = sub_data["status"]
    elif event["type"] == "customer.subscription.deleted":
        sub_data = event["data"]["object"]
        result = await db.execute(
            select(Subscription).where(Subscription.stripe_subscription_id == sub_data["id"])
        )
        sub = result.scalar_one_or_none()
        if sub:
            sub.status = "cancelled"

    return {"status": "processed"}
