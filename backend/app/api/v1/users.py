from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query

from sqlalchemy import func, select

from sqlalchemy.ext.asyncio import AsyncSession



from app.core.database import get_db

from app.core.deps import get_current_user

from app.models.user import RefreshToken, User, UserSportPreference

from app.models.video import AIAnalysis, AIReport

from app.schemas.auth import UserResponse

from app.core.security import get_password_hash, verify_password

from app.schemas.user import ChangePasswordRequest, DashboardResponse, ProgressResponse, ReportSummary, UserUpdateRequest

from app.services.auth_service import _build_user_response

from app.services.user_insights import (

    build_ai_recommendation,

    per_skill_trends,

    practice_reminder,

    recommended_drills,

    sessions_this_week,

    user_badges,

    weekly_goal_percent,

    compute_streak_days,

    _all_reports,

    WEEKLY_GOAL_ANALYSES,

)



router = APIRouter(prefix="/users", tags=["Users"])





@router.get("/me", response_model=UserResponse)

async def get_me(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):

    return await _build_user_response(db, user)





@router.patch("/me", response_model=UserResponse)

async def update_me(

    body: UserUpdateRequest,

    user: User = Depends(get_current_user),

    db: AsyncSession = Depends(get_db),

):

    if body.name is not None:

        user.name = body.name

    if body.age is not None:

        user.age = body.age

    if body.gender is not None:

        user.gender = body.gender

    if body.skill_level is not None:

        user.skill_level = body.skill_level

    if body.timezone is not None:

        user.timezone = body.timezone

    if body.locale is not None:

        user.locale = body.locale

    if body.sport_preference_ids is not None:

        existing = await db.execute(select(UserSportPreference).where(UserSportPreference.user_id == user.id))

        for pref in existing.scalars():

            await db.delete(pref)

        for i, sport_id in enumerate(body.sport_preference_ids):

            db.add(UserSportPreference(user_id=user.id, sport_id=sport_id, is_primary=(i == 0)))

    if body.training_goals is not None:

        user.training_goals = body.training_goals

    if body.onboarding_completed is not None:

        user.onboarding_completed = body.onboarding_completed

    await db.commit()

    await db.refresh(user)

    return await _build_user_response(db, user)





@router.post("/me/password")

async def change_password(

    body: ChangePasswordRequest,

    user: User = Depends(get_current_user),

    db: AsyncSession = Depends(get_db),

):

    if not user.password_hash or not verify_password(body.current_password, user.password_hash):

        raise HTTPException(status_code=400, detail="Current password is incorrect")

    user.password_hash = get_password_hash(body.new_password)

    return {"message": "Password updated successfully"}


@router.delete("/me")
async def delete_account(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Soft-delete the signed-in account and revoke refresh tokens."""
    user.deleted_at = datetime.now(timezone.utc)
    user.is_active = False
    user.email = f"deleted_{user.id}@deleted.ekkou.local"
    user.name = "Deleted User"
    user.password_hash = None
    user.oauth_provider = None
    user.oauth_provider_id = None
    user.profile_photo_url = None

    tokens = await db.execute(select(RefreshToken).where(RefreshToken.user_id == user.id))
    for token in tokens.scalars():
        token.revoked = True

    await db.commit()
    return {"message": "Account deleted successfully"}


async def _report_summaries(db: AsyncSession, reports: list[AIReport]) -> list[ReportSummary]:

    from app.services.report_builder import report_summary



    out = []

    for r in reports:

        s = await report_summary(db, r)

        out.append(ReportSummary(
            id=s['id'],
            overall_score=s['overall_score'],
            sport_name=s.get('sport_name'),
            skill_name=s.get('skill_name'),
            created_at=s['created_at'],
        ))

    return out





@router.get("/me/dashboard", response_model=DashboardResponse)
async def get_dashboard(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    import logging

    log = logging.getLogger(__name__)
    goals = user.training_goals if isinstance(user.training_goals, list) else []
    try:
        reports = await _all_reports(db, user.id)
        latest_three = reports[:3]
        all_count = await db.scalar(select(func.count()).select_from(AIReport).where(AIReport.user_id == user.id))
        avg_score = sum((r.overall_score or 0) for r in reports) / len(reports) if reports else 0.0
        latest = reports[0] if reports else None
        analysis = None
        if latest:
            analysis = await db.get(AIAnalysis, latest.analysis_id)

        try:
            latest_reports = await _report_summaries(db, latest_three)
        except Exception:
            log.exception("dashboard report summaries failed for user=%s", user.id)
            latest_reports = []

        return DashboardResponse(
            welcome_message=f"Welcome back, {user.name or 'Athlete'}!",
            performance_summary={
                "average_score": round(avg_score, 1),
                "total_analyses": all_count or len(reports),
            },
            latest_reports=latest_reports,
            ai_recommendation=build_ai_recommendation(latest),
            subscription_status={"plan": "Check /subscriptions/me", "status": "active"},
            progress_indicators={
                "weekly_goal_percent": await weekly_goal_percent(db, user.id),
                "weekly_goal_target": WEEKLY_GOAL_ANALYSES,
                "sessions_this_week": await sessions_this_week(db, user.id),
                "streak_days": await compute_streak_days(db, user.id),
                "training_goals": goals,
            },
            badges=await user_badges(db, user.id),
            recommended_drills=await recommended_drills(
                db, latest, analysis.sport_id if analysis else None, analysis.skill_id if analysis else None
            ),
            practice_reminder=await practice_reminder(db, user.id),
        )
    except Exception:
        log.exception("dashboard failed for user=%s", getattr(user, "id", None))
        # Last-resort empty shell — prefer partial data above when possible.
        return DashboardResponse(
            welcome_message=f"Welcome back, {user.name or 'Athlete'}!",
            performance_summary={"average_score": 0, "total_analyses": 0},
            latest_reports=[],
            ai_recommendation="Upload your clip and a player reference to get AI coaching.",
            subscription_status={"plan": "free", "status": "active"},
            progress_indicators={
                "weekly_goal_percent": 0,
                "weekly_goal_target": WEEKLY_GOAL_ANALYSES,
                "sessions_this_week": 0,
                "streak_days": 0,
                "training_goals": goals,
            },
            badges=[],
            recommended_drills=[],
            practice_reminder=None,
        )





@router.get("/me/progress", response_model=ProgressResponse)
async def get_progress(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    try:
        from app.services.user_insights import _as_utc_datetime

        reports = await _all_reports(db, user.id)
        scores = [r.overall_score or 0 for r in reports]
        week_sessions = await sessions_this_week(db, user.id)

        progression = []
        for r, s in zip(reports, scores):
            created = _as_utc_datetime(r.created_at)
            progression.append({
                "score": s,
                "date": str(created.date()) if created else "",
                "report_id": str(r.id),
            })

        return ProgressResponse(
            weekly_improvement={"change": round(scores[0] - scores[1], 1) if len(scores) >= 2 else 0},
            monthly_improvement={"average": round(sum(scores[:10]) / min(len(scores), 10), 1) if scores else 0},
            skill_progression=progression,
            training_consistency={
                "sessions_this_week": week_sessions,
                "streak_days": await compute_streak_days(db, user.id),
            },
            skill_trends=await per_skill_trends(db, user.id),
            badges=await user_badges(db, user.id),
            practice_reminder=await practice_reminder(db, user.id),
            weekly_goal_target=WEEKLY_GOAL_ANALYSES,
            weekly_goal_percent=await weekly_goal_percent(db, user.id),
        )
    except Exception:
        import logging

        logging.getLogger(__name__).exception("progress failed for user=%s", getattr(user, "id", None))
        return ProgressResponse(
            weekly_improvement={"change": 0},
            monthly_improvement={"average": 0},
            skill_progression=[],
            training_consistency={"sessions_this_week": 0, "streak_days": 0},
            skill_trends=[],
            badges=[],
            practice_reminder={"message": "Progress is temporarily unavailable. Pull to refresh.", "days_since": None},
            weekly_goal_target=WEEKLY_GOAL_ANALYSES,
            weekly_goal_percent=0,
        )





@router.get("/leaderboard")

async def skill_leaderboard(

    skill_id: UUID = Query(...),

    db: AsyncSession = Depends(get_db),

    user: User = Depends(get_current_user),

):

    """Anonymous percentile ranking for a skill (opt-in via having a public analysis)."""

    result = await db.execute(

        select(AIReport.overall_score, User.name)

        .join(AIAnalysis, AIReport.analysis_id == AIAnalysis.id)

        .join(User, AIReport.user_id == User.id)

        .where(AIAnalysis.skill_id == skill_id, AIReport.overall_score.isnot(None))

        .order_by(AIReport.overall_score.desc())

        .limit(50)

    )

    rows = result.all()

    scores = [r[0] for r in rows]

    user_best = await db.scalar(

        select(func.max(AIReport.overall_score))

        .join(AIAnalysis, AIReport.analysis_id == AIAnalysis.id)

        .where(AIReport.user_id == user.id, AIAnalysis.skill_id == skill_id)

    )

    percentile = None

    if user_best is not None and scores:

        below = sum(1 for s in scores if s < user_best)

        percentile = round(below / len(scores) * 100)

    return {

        "skill_id": str(skill_id),

        "top_athletes": [

            {"rank": i + 1, "score": score, "name": (name or "Athlete")[:1] + "***"}

            for i, (score, name) in enumerate(rows[:10])

        ],

        "your_best": user_best,

        "your_percentile": percentile,

        "total_ranked": len(scores),

    }

