from fastapi import APIRouter, Depends, Header, HTTPException, Request
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession
from uuid import UUID

from app.core.database import get_db
from app.core.deps import get_current_user, require_roles
from app.models.user import User
from app.core.config import settings
from app.services import google_play_billing, stripe_service

router = APIRouter(prefix="/subscriptions", tags=["Subscriptions"])
plans_router = APIRouter(prefix="/plans", tags=["Plans"])
admin_plans_router = APIRouter(prefix="/admin/plans", tags=["Admin Plans"])


class PlanUpdateBody(BaseModel):
    name: str | None = None
    price_monthly_cents: int | None = Field(None, ge=0)
    price_yearly_cents: int | None = Field(None, ge=0)
    limits: dict | None = None
    features: dict | None = None
    is_active: bool | None = None


class ActivateBody(BaseModel):
    plan_slug: str = stripe_service.DEFAULT_PLAN_SLUG


class GoogleVerifyBody(BaseModel):
    product_id: str
    purchase_token: str
    plan_slug: str = stripe_service.DEFAULT_PLAN_SLUG


@plans_router.get("")
async def list_plans(db: AsyncSession = Depends(get_db)):
    plans = await stripe_service.get_active_plans(db)
    return [
        {
            "id": str(p.id),
            "name": p.name,
            "slug": p.slug,
            "price_monthly_cents": p.price_monthly_cents,
            "price_yearly_cents": p.price_yearly_cents,
            "price_one_time_cents": p.price_one_time_cents,
            "features": p.features,
            "limits": p.limits,
            "trial_days": p.trial_days,
            "google_play_product_id": p.google_play_product_id or settings.google_play_product_id,
            "billing_type": "lifetime" if (p.price_one_time_cents or 0) > 0 else "subscription",
        }
        for p in plans
    ]


@admin_plans_router.get("")
async def admin_list_plans(
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    from sqlalchemy import select
    from app.models.subscription import SubscriptionPlan

    result = await db.execute(select(SubscriptionPlan).order_by(SubscriptionPlan.sort_order))
    plans = result.scalars().all()
    return [
        {
            "id": str(p.id),
            "name": p.name,
            "slug": p.slug,
            "price_monthly_cents": p.price_monthly_cents,
            "price_yearly_cents": p.price_yearly_cents,
            "limits": p.limits,
            "features": p.features,
            "is_active": p.is_active,
        }
        for p in plans
    ]


@admin_plans_router.patch("/{plan_id}")
async def admin_update_plan(
    plan_id: UUID,
    body: PlanUpdateBody,
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    from app.models.subscription import SubscriptionPlan

    plan = await db.get(SubscriptionPlan, plan_id)
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    for field, value in body.model_dump(exclude_unset=True).items():
        setattr(plan, field, value)
    await db.flush()
    return {
        "id": str(plan.id),
        "name": plan.name,
        "slug": plan.slug,
        "price_monthly_cents": plan.price_monthly_cents,
        "price_yearly_cents": plan.price_yearly_cents,
        "limits": plan.limits,
        "features": plan.features,
        "is_active": plan.is_active,
    }


@router.post("/checkout")
async def checkout(
    plan_slug: str = stripe_service.DEFAULT_PLAN_SLUG,
    billing_cycle: str = "monthly",
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await stripe_service.create_checkout_session(db, user, plan_slug, billing_cycle)
    if "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    return result


@router.post("/activate")
async def activate_subscription(
    body: ActivateBody,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Subscribe without payment — local dev only. Android production must use /google/verify."""
    if settings.app_env == "production":
        raise HTTPException(
            status_code=400,
            detail="Use Google Play Billing on Android. This endpoint is for development only.",
        )
    result = await stripe_service.activate_local_subscription(db, user, body.plan_slug)
    if "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    await db.commit()
    return result


@router.post("/google/verify")
async def verify_google_play_subscription(
    body: GoogleVerifyBody,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Verify a Google Play one-time purchase and unlock the user's plan."""
    result = await google_play_billing.activate_google_purchase(
        db,
        user,
        body.plan_slug,
        body.product_id,
        body.purchase_token,
    )
    if "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    await db.commit()
    return result


@router.post("/google/restore")
async def restore_google_play_subscription(
    body: GoogleVerifyBody,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Restore an existing Google Play lifetime purchase for the signed-in user."""
    return await verify_google_play_subscription(body, user, db)


@router.get("/me")
async def my_subscription(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    sub = await stripe_service.get_user_subscription(db, user.id)
    if not sub:
        return {"status": "none"}
    from sqlalchemy import select
    from app.models.subscription import SubscriptionPlan

    plan = await db.get(SubscriptionPlan, sub.plan_id)
    return {
        "status": sub.status,
        "plan": plan.slug if plan else None,
        "plan_name": plan.name if plan else None,
        "price_monthly_cents": plan.price_monthly_cents if plan else None,
        "price_one_time_cents": plan.price_one_time_cents if plan else None,
        "billing_type": "lifetime" if plan and (plan.price_one_time_cents or 0) > 0 else "subscription",
        "analyses_used": sub.analyses_used,
        "limits": plan.limits if plan else {},
        "current_period_end": sub.current_period_end,
    }


@router.post("/portal")
async def billing_portal(user: User = Depends(get_current_user)):
    result = await stripe_service.create_portal_session(user)
    if "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    return result


webhooks_router = APIRouter(prefix="/webhooks", tags=["Webhooks"])


@webhooks_router.post("/stripe")
async def stripe_webhook(
    request: Request,
    db: AsyncSession = Depends(get_db),
    stripe_signature: str = Header(None, alias="Stripe-Signature"),
):
    payload = await request.body()
    result = await stripe_service.handle_stripe_webhook(db, payload, stripe_signature or "")
    if "error" in result:
        raise HTTPException(status_code=400, detail=result["error"])
    return result
