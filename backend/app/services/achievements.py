"""Achievement definitions and awarding after analysis."""
from __future__ import annotations

from datetime import date, datetime

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.notification import Achievement, UserAchievement
from app.models.video import AIAnalysis, AIReport

ACHIEVEMENT_DEFS = [
    ("first_analysis", "First Rep", "Completed your first movement analysis.", "flag"),
    ("score_70", "Solid Form", "Reached 70% overall match score.", "star"),
    ("score_85", "Elite Sync", "Reached 85% overall match score.", "emoji_events"),
    ("streak_3", "3-Day Streak", "Analyzed on 3 consecutive days.", "local_fire_department"),
    ("streak_7", "Week Warrior", "7-day analysis streak.", "whatshot"),
    ("ten_analyses", "Dedicated Athlete", "Completed 10 analyses.", "fitness_center"),
]


async def ensure_achievements(db: AsyncSession) -> None:
    for slug, name, desc, icon in ACHIEVEMENT_DEFS:
        exists = await db.scalar(select(Achievement).where(Achievement.slug == slug))
        if not exists:
            db.add(Achievement(slug=slug, name=name, description=desc, icon=icon))
    await db.commit()


async def _award(db: AsyncSession, user_id, slug: str) -> None:
    ach = await db.scalar(select(Achievement).where(Achievement.slug == slug))
    if not ach:
        return
    exists = await db.scalar(
        select(UserAchievement).where(UserAchievement.user_id == user_id, UserAchievement.achievement_id == ach.id)
    )
    if not exists:
        db.add(UserAchievement(user_id=user_id, achievement_id=ach.id))


def _as_date(value) -> date | None:
    """Normalize SQLite/Postgres date() results (date, datetime, or 'YYYY-MM-DD' string)."""
    if value is None:
        return None
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    if isinstance(value, str):
        text = value.strip()[:10]
        try:
            return date.fromisoformat(text)
        except ValueError:
            return None
    return None


def _sync_compute_streak_days(db, user_id) -> int:
    """Sync streak calculation for Celery workers (mirrors user_insights.compute_streak_days)."""
    result = db.execute(
        select(func.date(AIAnalysis.processing_completed_at))
        .where(
            AIAnalysis.user_id == user_id,
            AIAnalysis.status == "completed",
            AIAnalysis.processing_completed_at.isnot(None),
        )
        .distinct()
        .order_by(func.date(AIAnalysis.processing_completed_at).desc())
        .limit(60)
    )
    days = [d for d in (_as_date(row[0]) for row in result.all()) if d is not None]
    if not days:
        return 0
    streak = 1
    for i in range(1, len(days)):
        if (days[i - 1] - days[i]).days == 1:
            streak += 1
        else:
            break
    return streak


async def check_achievements_after_analysis(db: AsyncSession, user_id, report: AIReport) -> list[str]:
    await ensure_achievements(db)
    return await _check_and_award(db, user_id, report)


def sync_check_achievements_after_analysis(db, user_id, report: AIReport) -> list[str]:
    """Sync variant for Celery workers."""
    for slug, name, desc, icon in ACHIEVEMENT_DEFS:
        exists = db.execute(select(Achievement).where(Achievement.slug == slug)).scalar_one_or_none()
        if not exists:
            db.add(Achievement(slug=slug, name=name, description=desc, icon=icon))
    db.flush()
    earned: list[str] = []
    total = db.execute(
        select(func.count()).select_from(AIAnalysis).where(AIAnalysis.user_id == user_id, AIAnalysis.status == "completed")
    ).scalar()
    if total == 1:
        _sync_award(db, user_id, "first_analysis")
        earned.append("first_analysis")
    if total and total >= 10:
        _sync_award(db, user_id, "ten_analyses")
        earned.append("ten_analyses")
    score = report.overall_score or 0
    if score >= 70:
        _sync_award(db, user_id, "score_70")
        earned.append("score_70")
    if score >= 85:
        _sync_award(db, user_id, "score_85")
        earned.append("score_85")

    streak = _sync_compute_streak_days(db, user_id)
    if streak >= 3:
        _sync_award(db, user_id, "streak_3")
        earned.append("streak_3")
    if streak >= 7:
        _sync_award(db, user_id, "streak_7")
        earned.append("streak_7")

    db.flush()
    return earned


def _sync_award(db, user_id, slug: str) -> None:
    ach = db.execute(select(Achievement).where(Achievement.slug == slug)).scalar_one_or_none()
    if not ach:
        return
    exists = db.execute(
        select(UserAchievement).where(UserAchievement.user_id == user_id, UserAchievement.achievement_id == ach.id)
    ).scalar_one_or_none()
    if not exists:
        db.add(UserAchievement(user_id=user_id, achievement_id=ach.id))


async def _check_and_award(db: AsyncSession, user_id, report: AIReport) -> list[str]:
    earned: list[str] = []
    total = await db.scalar(
        select(func.count()).select_from(AIAnalysis).where(AIAnalysis.user_id == user_id, AIAnalysis.status == "completed")
    )
    if total == 1:
        await _award(db, user_id, "first_analysis")
        earned.append("first_analysis")
    if total and total >= 10:
        await _award(db, user_id, "ten_analyses")
        earned.append("ten_analyses")

    score = report.overall_score or 0
    if score >= 70:
        await _award(db, user_id, "score_70")
        earned.append("score_70")
    if score >= 85:
        await _award(db, user_id, "score_85")
        earned.append("score_85")

    from app.services.user_insights import compute_streak_days

    streak = await compute_streak_days(db, user_id)
    if streak >= 3:
        await _award(db, user_id, "streak_3")
        earned.append("streak_3")
    if streak >= 7:
        await _award(db, user_id, "streak_7")
        earned.append("streak_7")

    await db.flush()
    return earned
