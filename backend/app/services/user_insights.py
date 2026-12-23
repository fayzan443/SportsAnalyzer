"""Dashboard, progress, streaks, badges, and coaching tips from real report data."""
from __future__ import annotations

from datetime import date, datetime, timedelta, timezone

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.notification import Achievement, UserAchievement
from app.models.sport import ProfessionalVideo, Skill, Sport
from app.models.video import AIAnalysis, AIReport


WEEKLY_GOAL_ANALYSES = 3


def _as_date(value) -> date | None:
    if value is None:
        return None
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    if isinstance(value, str):
        try:
            return date.fromisoformat(value.strip()[:10])
        except ValueError:
            return None
    return None


def _as_utc_datetime(value) -> datetime | None:
    """Normalize SQLite/Postgres timestamps (aware, naive, or ISO string) to UTC-aware."""
    if value is None:
        return None
    if isinstance(value, datetime):
        if value.tzinfo is None:
            return value.replace(tzinfo=timezone.utc)
        return value.astimezone(timezone.utc)
    if isinstance(value, date) and not isinstance(value, datetime):
        return datetime(value.year, value.month, value.day, tzinfo=timezone.utc)
    if isinstance(value, str):
        text = value.strip()
        if not text:
            return None
        try:
            if text.endswith("Z"):
                text = text[:-1] + "+00:00"
            dt = datetime.fromisoformat(text)
            if dt.tzinfo is None:
                return dt.replace(tzinfo=timezone.utc)
            return dt.astimezone(timezone.utc)
        except ValueError:
            d = _as_date(value)
            if d is None:
                return None
            return datetime(d.year, d.month, d.day, tzinfo=timezone.utc)
    return None


def _week_start() -> datetime:
    now = datetime.now(timezone.utc)
    return (now - timedelta(days=now.weekday())).replace(hour=0, minute=0, second=0, microsecond=0)


async def _all_reports(db: AsyncSession, user_id) -> list[AIReport]:
    result = await db.execute(
        select(AIReport).where(AIReport.user_id == user_id).order_by(AIReport.created_at.desc()).limit(60)
    )
    return list(result.scalars().all())


async def compute_streak_days(db: AsyncSession, user_id) -> int:
    try:
        result = await db.execute(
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
    except Exception:
        return 0


async def sessions_this_week(db: AsyncSession, user_id) -> int:
    try:
        start = _week_start()
        count = await db.scalar(
            select(func.count())
            .select_from(AIAnalysis)
            .where(
                AIAnalysis.user_id == user_id,
                AIAnalysis.status == "completed",
                AIAnalysis.created_at >= start,
            )
        )
        return count or 0
    except Exception:
        return 0


async def weekly_goal_percent(db: AsyncSession, user_id) -> int:
    done = await sessions_this_week(db, user_id)
    return min(100, int(done / WEEKLY_GOAL_ANALYSES * 100))


async def practice_reminder(db: AsyncSession, user_id) -> dict:
    try:
        latest = await db.scalar(
            select(AIAnalysis.created_at)
            .where(AIAnalysis.user_id == user_id, AIAnalysis.status == "completed")
            .order_by(AIAnalysis.created_at.desc())
            .limit(1)
        )
        latest_dt = _as_utc_datetime(latest)
        if not latest_dt:
            return {"message": "Record your first analysis to start tracking progress.", "days_since": None}
        days = (datetime.now(timezone.utc) - latest_dt).days
        if days >= 5:
            return {"message": f"It's been {days} days since your last session — time for a check-in!", "days_since": days}
        if days >= 2:
            return {"message": f"{days} days since last analysis. A quick rep helps maintain form.", "days_since": days}
        return {"message": "Great consistency — keep your streak going!", "days_since": days}
    except Exception:
        return {"message": "Keep practicing — open Progress after each analysis.", "days_since": None}


def build_ai_recommendation(latest: AIReport | None) -> str:
    if not latest:
        return "Upload your video and a player reference to get personalized coaching."
    weaknesses = latest.weaknesses or []
    if isinstance(weaknesses, list) and weaknesses:
        focus = weaknesses[0] if isinstance(weaknesses[0], str) else str(weaknesses[0])
        return f"Based on your latest report: prioritize {focus.lower()} in your next practice session."
    detail = (latest.frame_markers or {}).get("comparison_detail") or {}
    joints = detail.get("joint_angles") or []
    dict_joints = [j for j in joints if isinstance(j, dict)]
    if dict_joints:
        worst = min(dict_joints, key=lambda j: float(j.get("match_pct") or 100))
        return (
            f"Focus on {worst.get('joint', 'form')} — your match was "
            f"{worst.get('match_pct', 0)}% on the last analysis."
        )
    if (latest.overall_score or 0) < 60:
        return "Work on timing and footwork drills — your movement sync has room to improve."
    return "Solid performance! Try a harder reference clip to push your technique further."


async def per_skill_trends(db: AsyncSession, user_id) -> list[dict]:
    try:
        result = await db.execute(
            select(AIReport, Sport.name, Skill.name, AIAnalysis.skill_id)
            .join(AIAnalysis, AIReport.analysis_id == AIAnalysis.id)
            .outerjoin(Sport, AIAnalysis.sport_id == Sport.id)
            .outerjoin(Skill, AIAnalysis.skill_id == Skill.id)
            .where(AIReport.user_id == user_id)
            .order_by(AIReport.created_at.desc())
            .limit(40)
        )
        by_skill: dict[str, dict] = {}
        for report, sport_name, skill_name, skill_id in result.all():
            key = str(skill_id) if skill_id else "unknown"
            label = f"{sport_name or 'Sport'} · {skill_name or 'Skill'}"
            by_skill.setdefault(
                key,
                {"skill_id": str(skill_id) if skill_id else None, "label": label, "history": []},
            )
            created = _as_utc_datetime(report.created_at)
            by_skill[key]["history"].append({
                "date": str(created.date()) if created else "",
                "score": report.overall_score,
                "report_id": str(report.id),
            })
        trends = []
        for data in by_skill.values():
            hist = list(reversed(data["history"][:12]))
            change = 0.0
            if len(hist) >= 2 and hist[0]["score"] is not None and hist[-1]["score"] is not None:
                change = round(hist[-1]["score"] - hist[0]["score"], 1)
            data["change"] = change
            data["history"] = hist
            trends.append(data)
        return trends
    except Exception:
        return []


async def user_badges(db: AsyncSession, user_id) -> list[dict]:
    try:
        result = await db.execute(
            select(Achievement, UserAchievement.earned_at)
            .join(UserAchievement, UserAchievement.achievement_id == Achievement.id)
            .where(UserAchievement.user_id == user_id)
            .order_by(UserAchievement.earned_at.desc())
        )
        out = []
        for a, earned_at in result.all():
            earned = _as_utc_datetime(earned_at)
            out.append({
                "slug": a.slug,
                "name": a.name,
                "description": a.description,
                "icon": a.icon,
                "earned_at": earned.isoformat() if earned else None,
            })
        return out
    except Exception:
        return []


async def recommended_drills(db: AsyncSession, latest: AIReport | None, sport_id=None, skill_id=None) -> list[dict]:
    if not latest:
        return []
    try:
        weaknesses = latest.weaknesses or []
        tags: list[str] = []
        if isinstance(weaknesses, list):
            for w in weaknesses[:3]:
                tags.extend(str(w).lower().split()[:4])
        query = select(ProfessionalVideo).where(ProfessionalVideo.is_active.is_(True))
        if sport_id:
            query = query.where(ProfessionalVideo.sport_id == sport_id)
        if skill_id:
            query = query.where(ProfessionalVideo.skill_id == skill_id)
        query = query.order_by(ProfessionalVideo.is_featured.desc(), ProfessionalVideo.view_count.desc()).limit(6)
        result = await db.execute(query)
        videos = result.scalars().all()
        out = []
        for v in videos:
            title_lower = (v.title or "").lower()
            desc = (v.description or "").lower()
            score = sum(1 for t in tags if t in title_lower or t in desc)
            out.append({
                "id": str(v.id),
                "title": v.title,
                "thumbnail_url": v.thumbnail_url,
                "relevance": score,
            })
        out.sort(key=lambda x: x["relevance"], reverse=True)
        return out[:4]
    except Exception:
        return []
