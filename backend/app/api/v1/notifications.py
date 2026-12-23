from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.deps import get_current_user, require_roles
from app.models.notification import DeviceToken, Notification, SupportTicket
from app.models.subscription import Payment, Subscription
from app.models.user import User
from app.models.video import AIAnalysis, AIReport, ComparisonVideo, UserVideo

router = APIRouter(prefix="/notifications", tags=["Notifications"])
admin_router = APIRouter(prefix="/admin", tags=["Admin"])


class DeviceTokenRequest(BaseModel):
    token: str
    platform: str = "android"


@router.get("")
async def list_notifications(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(Notification).where(Notification.user_id == user.id).order_by(Notification.sent_at.desc()).limit(50)
    )
    notifications = result.scalars().all()
    return [
        {
            "id": n.id,
            "type": n.type,
            "title": n.title,
            "body": n.body,
            "data": n.data or {},
            "is_read": n.is_read,
            "sent_at": n.sent_at,
        }
        for n in notifications
    ]


@router.get("/unread-count")
async def unread_count(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    from sqlalchemy import func

    count = await db.scalar(
        select(func.count()).select_from(Notification).where(
            Notification.user_id == user.id, Notification.is_read.is_(False)
        )
    )
    return {"count": count or 0}


@router.patch("/read-all")
async def mark_all_read(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    from sqlalchemy import update

    now = datetime.now(timezone.utc)
    result = await db.execute(
        update(Notification)
        .where(Notification.user_id == user.id, Notification.is_read.is_(False))
        .values(is_read=True, read_at=now)
    )
    return {"message": f"Marked {result.rowcount} notifications as read"}


@router.patch("/{notification_id}/read")
async def mark_read(
    notification_id: UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    notification = await db.get(Notification, notification_id)
    if not notification or notification.user_id != user.id:
        raise HTTPException(status_code=404, detail="Notification not found")
    notification.is_read = True
    notification.read_at = datetime.now(timezone.utc)
    return {"message": "Marked as read"}


@router.post("/device-token")
async def register_device(
    body: DeviceTokenRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    token = body.token.strip()
    if not token:
        raise HTTPException(status_code=400, detail="Token required")
    existing = await db.scalar(select(DeviceToken).where(DeviceToken.token == token))
    if existing:
        existing.user_id = user.id
        existing.platform = body.platform
    else:
        db.add(DeviceToken(user_id=user.id, token=token, platform=body.platform))
    return {"message": "Device token registered"}


@admin_router.get("/dashboard")
async def admin_dashboard(
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    from datetime import timedelta
    from pathlib import Path

    from app.core.config import settings

    now = datetime.now(timezone.utc)
    week_ago = now - timedelta(days=7)

    total_users = await db.scalar(select(func.count()).select_from(User).where(User.deleted_at.is_(None)))
    active_subs = await db.scalar(
        select(func.count()).select_from(Subscription).where(Subscription.status == "active")
    )
    total_analyses = await db.scalar(select(func.count()).select_from(AIAnalysis))
    revenue = await db.scalar(
        select(func.coalesce(func.sum(Payment.amount_cents), 0)).where(Payment.status == "succeeded")
    )

    # Prefer real disk usage — DB file_size_bytes can be stale/inflated vs processed copies
    disk_bytes = 0
    root = Path(settings.local_storage_path)
    if root.exists():
        for p in root.rglob("*"):
            if p.is_file():
                try:
                    disk_bytes += p.stat().st_size
                except OSError:
                    pass
    if disk_bytes <= 0:
        user_bytes = await db.scalar(select(func.coalesce(func.sum(UserVideo.file_size_bytes), 0))) or 0
        comparison_bytes = await db.scalar(select(func.coalesce(func.sum(ComparisonVideo.file_size_bytes), 0))) or 0
        disk_bytes = int(user_bytes) + int(comparison_bytes)

    storage_gb = round(disk_bytes / (1024 ** 3), 3)
    storage_mb = round(disk_bytes / (1024 ** 2), 1)

    user_video_count = await db.scalar(
        select(func.count()).select_from(UserVideo).where(UserVideo.deleted_at.is_(None))
    )
    comparison_video_count = await db.scalar(
        select(func.count()).select_from(ComparisonVideo).where(ComparisonVideo.deleted_at.is_(None))
    )
    from app.models.sport import ProfessionalVideo

    pro_video_count = await db.scalar(
        select(func.count()).select_from(ProfessionalVideo).where(ProfessionalVideo.is_active.is_(True))
    )

    pending = await db.scalar(
        select(func.count()).select_from(AIAnalysis).where(AIAnalysis.status.in_(["queued", "processing"]))
    )
    failed_7d = await db.scalar(
        select(func.count()).select_from(AIAnalysis).where(
            AIAnalysis.status == "failed",
            AIAnalysis.created_at >= week_ago,
        )
    )
    completed_7d = await db.scalar(
        select(func.count()).select_from(AIAnalysis).where(
            AIAnalysis.status == "completed",
            AIAnalysis.created_at >= week_ago,
        )
    )
    new_users_7d = await db.scalar(
        select(func.count()).select_from(User).where(User.deleted_at.is_(None), User.created_at >= week_ago)
    )
    open_tickets = await db.scalar(
        select(func.count()).select_from(SupportTicket).where(SupportTicket.status.in_(["open", "in_progress"]))
    )
    reports_count = await db.scalar(select(func.count()).select_from(AIReport))
    avg_score = await db.scalar(select(func.avg(AIReport.overall_score)).where(AIReport.overall_score.isnot(None)))

    return {
        "total_users": total_users or 0,
        "active_subscriptions": active_subs or 0,
        "total_analyses": total_analyses or 0,
        "revenue_cents": revenue or 0,
        "storage_usage_gb": storage_gb,
        "storage_usage_mb": storage_mb,
        "storage_bytes": disk_bytes,
        "user_video_count": user_video_count or 0,
        "comparison_video_count": comparison_video_count or 0,
        "pro_video_count": pro_video_count or 0,
        "pending_analyses": pending or 0,
        "failed_analyses_7d": failed_7d or 0,
        "completed_analyses_7d": completed_7d or 0,
        "new_users_7d": new_users_7d or 0,
        "open_tickets": open_tickets or 0,
        "total_reports": reports_count or 0,
        "avg_overall_score": round(float(avg_score or 0), 1),
    }


@admin_router.get("/users")
async def admin_list_users(
    search: str | None = None,
    page: int = 1,
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    query = select(User).where(User.deleted_at.is_(None))
    if search:
        query = query.where(User.email.ilike(f"%{search}%") | User.name.ilike(f"%{search}%"))
    query = query.order_by(User.created_at.desc()).offset((page - 1) * 20).limit(20)
    result = await db.execute(query)
    users = result.scalars().all()
    return [
        {
            "id": u.id,
            "email": u.email,
            "name": u.name,
            "is_active": u.is_active,
            "is_suspended": u.is_suspended,
            "email_verified": u.email_verified,
            "created_at": u.created_at,
        }
        for u in users
    ]


@admin_router.patch("/users/{user_id}/suspend")
async def suspend_user(
    user_id: UUID,
    admin: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    target = await db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=404, detail="User not found")
    if target.id == admin.id:
        raise HTTPException(status_code=400, detail="Cannot suspend your own account")
    target.is_suspended = True
    return {"message": "User suspended"}


@admin_router.patch("/users/{user_id}/unsuspend")
async def unsuspend_user(
    user_id: UUID,
    admin: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    target = await db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=404, detail="User not found")
    target.is_suspended = False
    return {"message": "User unsuspended"}


class UpdateTicketRequest(BaseModel):
    status: str | None = None
    priority: str | None = None


@admin_router.get("/support/tickets")
async def admin_list_tickets(
    status: str | None = None,
    page: int = 1,
    user: User = Depends(require_roles("admin", "super_admin", "moderator")),
    db: AsyncSession = Depends(get_db),
):
    query = select(SupportTicket).order_by(SupportTicket.created_at.desc())
    if status:
        query = query.where(SupportTicket.status == status)
    query = query.offset((page - 1) * 50).limit(50)
    result = await db.execute(query)
    tickets = result.scalars().all()
    user_ids = {t.user_id for t in tickets}
    users = {}
    if user_ids:
        user_rows = await db.execute(select(User).where(User.id.in_(user_ids)))
        users = {u.id: u for u in user_rows.scalars().all()}
    return [
        {
            "id": t.id,
            "subject": t.subject,
            "description": t.description,
            "status": t.status,
            "priority": t.priority,
            "created_at": t.created_at,
            "resolved_at": t.resolved_at,
            "user": {
                "id": users[t.user_id].id,
                "email": users[t.user_id].email,
                "name": users[t.user_id].name,
            }
            if t.user_id in users
            else None,
        }
        for t in tickets
    ]


@admin_router.patch("/support/tickets/{ticket_id}")
async def admin_update_ticket(
    ticket_id: UUID,
    body: UpdateTicketRequest,
    admin: User = Depends(require_roles("admin", "super_admin", "moderator")),
    db: AsyncSession = Depends(get_db),
):
    ticket = await db.get(SupportTicket, ticket_id)
    if not ticket:
        raise HTTPException(status_code=404, detail="Ticket not found")
    allowed_status = {"open", "in_progress", "resolved", "closed"}
    allowed_priority = {"low", "normal", "high", "urgent"}
    if body.status is not None:
        if body.status not in allowed_status:
            raise HTTPException(status_code=400, detail="Invalid status")
        ticket.status = body.status
        if body.status in ("resolved", "closed") and not ticket.resolved_at:
            ticket.resolved_at = datetime.now(timezone.utc)
        if body.status in ("open", "in_progress"):
            ticket.resolved_at = None
        ticket.assigned_to = admin.id
    if body.priority is not None:
        if body.priority not in allowed_priority:
            raise HTTPException(status_code=400, detail="Invalid priority")
        ticket.priority = body.priority
    return {
        "id": ticket.id,
        "status": ticket.status,
        "priority": ticket.priority,
        "resolved_at": ticket.resolved_at,
        "message": "Ticket updated",
    }


@admin_router.get("/analyses/queue")
async def analysis_queue(
    user: User = Depends(require_roles("admin", "super_admin", "moderator")),
    db: AsyncSession = Depends(get_db),
):
    from datetime import timedelta

    result = await db.execute(
        select(AIAnalysis).where(AIAnalysis.status.in_(["queued", "processing"])).order_by(AIAnalysis.created_at)
    )
    analyses = result.scalars().all()
    failed_recent = await db.scalar(
        select(func.count()).select_from(AIAnalysis).where(
            AIAnalysis.status == "failed",
            AIAnalysis.created_at >= datetime.now(timezone.utc) - timedelta(days=7),
        )
    )
    avg_progress = (
        sum(a.progress or 0 for a in analyses) / len(analyses) if analyses else 0
    )
    return {
        "queue": [
            {
                "id": a.id,
                "status": a.status,
                "progress": a.progress,
                "mode": a.mode,
                "created_at": a.created_at,
                "error_message": a.error_message,
                "wait_minutes": round((datetime.now(timezone.utc) - a.created_at).total_seconds() / 60, 1),
            }
            for a in analyses
        ],
        "stats": {
            "pending": len(analyses),
            "failed_last_7d": failed_recent or 0,
            "avg_progress": round(avg_progress, 1),
        },
    }


@admin_router.get("/analytics/funnel")
async def analytics_funnel(
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    total_users = await db.scalar(select(func.count()).select_from(User).where(User.deleted_at.is_(None)))
    verified = await db.scalar(select(func.count()).select_from(User).where(User.email_verified.is_(True), User.deleted_at.is_(None)))
    with_analysis = await db.scalar(
        select(func.count(func.distinct(AIAnalysis.user_id))).where(AIAnalysis.status == "completed")
    )
    subscribed = await db.scalar(
        select(func.count()).select_from(Subscription).where(Subscription.status.in_(["active", "trialing"]))
    )
    return {
        "registered": total_users or 0,
        "email_verified": verified or 0,
        "completed_analysis": with_analysis or 0,
        "active_subscribers": subscribed or 0,
        "conversion_rates": {
            "verify_rate": round((verified or 0) / max(total_users or 1, 1) * 100, 1),
            "analysis_rate": round((with_analysis or 0) / max(verified or 1, 1) * 100, 1),
            "subscribe_rate": round((subscribed or 0) / max(with_analysis or 1, 1) * 100, 1),
        },
    }


@admin_router.get("/prompts")
async def get_coaching_prompts(user: User = Depends(require_roles("admin", "super_admin"))):
    import json
    from pathlib import Path

    path = Path(__file__).resolve().parents[2] / "data" / "coaching_prompts.json"
    if not path.exists():
        return {"system_prompt": "", "user_template": ""}
    return json.loads(path.read_text())


@admin_router.patch("/prompts")
async def update_coaching_prompts(
    body: dict,
    user: User = Depends(require_roles("admin", "super_admin")),
):
    import json
    from pathlib import Path

    path = Path(__file__).resolve().parents[2] / "data" / "coaching_prompts.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(body, indent=2))
    return {"message": "Prompts updated"}


@admin_router.get("/analytics/overview")
async def analytics_overview(
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    from collections import defaultdict
    from datetime import timedelta

    from app.models.sport import Skill, Sport

    now = datetime.now(timezone.utc)
    days = 14
    since = now - timedelta(days=days)

    reports_count = await db.scalar(select(func.count()).select_from(AIReport))
    failed = await db.scalar(select(func.count()).select_from(AIAnalysis).where(AIAnalysis.status == "failed"))
    completed = await db.scalar(select(func.count()).select_from(AIAnalysis).where(AIAnalysis.status == "completed"))
    queued = await db.scalar(select(func.count()).select_from(AIAnalysis).where(AIAnalysis.status == "queued"))
    processing = await db.scalar(
        select(func.count()).select_from(AIAnalysis).where(AIAnalysis.status == "processing")
    )

    status_rows = await db.execute(select(AIAnalysis.status, func.count()).group_by(AIAnalysis.status))
    by_status = {row[0]: row[1] for row in status_rows.all()}

    mode_rows = await db.execute(select(AIAnalysis.mode, func.count()).group_by(AIAnalysis.mode))
    by_mode = {row[0]: row[1] for row in mode_rows.all()}

    recent = await db.execute(
        select(AIAnalysis.created_at, AIAnalysis.status).where(AIAnalysis.created_at >= since)
    )
    daily_completed: dict[str, int] = defaultdict(int)
    daily_failed: dict[str, int] = defaultdict(int)
    daily_total: dict[str, int] = defaultdict(int)
    for created_at, status in recent.all():
        if not created_at:
            continue
        day = created_at.astimezone(timezone.utc).date().isoformat()
        daily_total[day] += 1
        if status == "completed":
            daily_completed[day] += 1
        elif status == "failed":
            daily_failed[day] += 1

    user_recent = await db.execute(select(User.created_at).where(User.deleted_at.is_(None), User.created_at >= since))
    daily_users: dict[str, int] = defaultdict(int)
    for (created_at,) in user_recent.all():
        if created_at:
            daily_users[created_at.astimezone(timezone.utc).date().isoformat()] += 1

    day_keys = [(now - timedelta(days=i)).date().isoformat() for i in range(days - 1, -1, -1)]
    analyses_series = [
        {
            "date": d,
            "total": daily_total.get(d, 0),
            "completed": daily_completed.get(d, 0),
            "failed": daily_failed.get(d, 0),
        }
        for d in day_keys
    ]
    users_series = [{"date": d, "count": daily_users.get(d, 0)} for d in day_keys]

    avg_score = await db.scalar(select(func.avg(AIReport.overall_score)).where(AIReport.overall_score.isnot(None)))
    score_rows = await db.execute(
        select(AIReport.overall_score).where(AIReport.overall_score.isnot(None)).order_by(AIReport.overall_score)
    )
    scores = [float(s) for (s,) in score_rows.all()]
    buckets = {"0-39": 0, "40-59": 0, "60-79": 0, "80-100": 0}
    for s in scores:
        if s < 40:
            buckets["0-39"] += 1
        elif s < 60:
            buckets["40-59"] += 1
        elif s < 80:
            buckets["60-79"] += 1
        else:
            buckets["80-100"] += 1
    median = scores[len(scores) // 2] if scores else 0.0

    sport_rows = await db.execute(
        select(Sport.name, func.count())
        .join(AIAnalysis, AIAnalysis.sport_id == Sport.id)
        .group_by(Sport.name)
        .order_by(func.count().desc())
        .limit(8)
    )
    top_sports = [{"name": name, "count": count} for name, count in sport_rows.all()]

    skill_rows = await db.execute(
        select(Skill.name, func.count())
        .join(AIAnalysis, AIAnalysis.skill_id == Skill.id)
        .group_by(Skill.name)
        .order_by(func.count().desc())
        .limit(8)
    )
    top_skills = [{"name": name, "count": count} for name, count in skill_rows.all()]

    failed_rows = await db.execute(
        select(AIAnalysis)
        .where(AIAnalysis.status == "failed")
        .order_by(AIAnalysis.created_at.desc())
        .limit(15)
    )
    recent_failures = [
        {
            "id": a.id,
            "mode": a.mode,
            "error_message": (a.error_message or "")[:200],
            "created_at": a.created_at,
        }
        for a in failed_rows.scalars().all()
    ]

    ticket_rows = await db.execute(select(SupportTicket.status, func.count()).group_by(SupportTicket.status))
    tickets_by_status = {row[0]: row[1] for row in ticket_rows.all()}

    user_bytes = await db.scalar(select(func.coalesce(func.sum(UserVideo.file_size_bytes), 0))) or 0
    comparison_bytes = await db.scalar(select(func.coalesce(func.sum(ComparisonVideo.file_size_bytes), 0))) or 0

    return {
        "total_reports": reports_count or 0,
        "failed_analyses": failed or 0,
        "completed_analyses": completed or 0,
        "queued_analyses": queued or 0,
        "processing_analyses": processing or 0,
        "by_status": by_status,
        "by_mode": by_mode,
        "analyses_daily": analyses_series,
        "users_daily": users_series,
        "avg_overall_score": round(float(avg_score or 0), 1),
        "median_overall_score": round(float(median), 1),
        "score_buckets": buckets,
        "top_sports": top_sports,
        "top_skills": top_skills,
        "recent_failures": recent_failures,
        "tickets_by_status": tickets_by_status,
        "storage": {
            "user_videos_gb": round(user_bytes / (1024 ** 3), 3),
            "comparison_videos_gb": round(comparison_bytes / (1024 ** 3), 3),
            "total_gb": round((user_bytes + comparison_bytes) / (1024 ** 3), 3),
        },
    }


@admin_router.get("/analytics/reports")
async def analytics_reports(
    page: int = 1,
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    from app.models.sport import Skill, Sport

    page = max(1, page)
    offset = (page - 1) * 30
    total = await db.scalar(select(func.count()).select_from(AIReport)) or 0

    result = await db.execute(
        select(AIReport, AIAnalysis, User, Sport, Skill)
        .join(AIAnalysis, AIAnalysis.id == AIReport.analysis_id)
        .join(User, User.id == AIReport.user_id)
        .outerjoin(Sport, Sport.id == AIAnalysis.sport_id)
        .outerjoin(Skill, Skill.id == AIAnalysis.skill_id)
        .order_by(AIReport.created_at.desc())
        .offset(offset)
        .limit(30)
    )
    rows = result.all()
    items = []
    for report, analysis, u, sport, skill in rows:
        items.append(
            {
                "id": report.id,
                "analysis_id": analysis.id,
                "user_email": u.email if u else None,
                "user_name": u.name if u else None,
                "sport": sport.name if sport else None,
                "skill": skill.name if skill else None,
                "mode": analysis.mode,
                "status": analysis.status,
                "overall_score": report.overall_score,
                "similarity_score": report.similarity_score,
                "technique_score": report.technique_score,
                "timing_score": report.timing_score,
                "created_at": report.created_at,
            }
        )
    return {"items": items, "page": page, "total": total, "page_size": 30}


@admin_router.get("/videos")
async def admin_list_videos(
    kind: str = "all",
    page: int = 1,
    user: User = Depends(require_roles("admin", "super_admin", "moderator")),
    db: AsyncSession = Depends(get_db),
):
    """List athlete uploads and/or comparison references for ops (not pro library)."""
    from pathlib import Path

    page = max(1, page)
    limit = 40
    offset = (page - 1) * limit
    items: list[dict] = []

    if kind in ("all", "user"):
        result = await db.execute(
            select(UserVideo, User)
            .join(User, User.id == UserVideo.user_id)
            .where(UserVideo.deleted_at.is_(None))
            .order_by(UserVideo.created_at.desc())
            .offset(offset if kind == "user" else 0)
            .limit(limit if kind == "user" else limit)
        )
        for video, u in result.all():
            items.append(
                {
                    "id": video.id,
                    "kind": "user",
                    "filename": video.original_filename,
                    "status": video.status,
                    "duration_seconds": video.duration_seconds,
                    "file_size_bytes": video.file_size_bytes,
                    "user_email": u.email if u else None,
                    "created_at": video.created_at,
                }
            )

    if kind in ("all", "comparison"):
        result = await db.execute(
            select(ComparisonVideo, User)
            .join(User, User.id == ComparisonVideo.user_id)
            .where(ComparisonVideo.deleted_at.is_(None))
            .order_by(ComparisonVideo.created_at.desc())
            .limit(limit)
        )
        for video, u in result.all():
            items.append(
                {
                    "id": video.id,
                    "kind": "comparison",
                    "filename": Path(video.s3_key).name if video.s3_key else "comparison.mp4",
                    "status": video.status,
                    "duration_seconds": video.duration_seconds,
                    "file_size_bytes": video.file_size_bytes,
                    "user_email": u.email if u else None,
                    "created_at": video.created_at,
                }
            )

    if kind == "all":
        items.sort(key=lambda x: x["created_at"] or datetime.min.replace(tzinfo=timezone.utc), reverse=True)
        items = items[:limit]

    return {"items": items, "page": page, "kind": kind}
