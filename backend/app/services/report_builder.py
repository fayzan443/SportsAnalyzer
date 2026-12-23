from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.sport import ProfessionalVideo, Skill, Sport
from app.models.video import AIAnalysis, AIReport, ComparisonVideo, UserVideo
from app.services.video_media import media_url, playback_s3_key


async def enrich_report(db: AsyncSession, report: AIReport) -> dict:
    """Build report payload with video playback URLs for the mobile app."""
    data = {
        "id": report.id,
        "analysis_id": report.analysis_id,
        "overall_score": report.overall_score,
        "ekko_score": report.overall_score,
        "similarity_score": report.similarity_score,
        "footwork_score": report.footwork_score,
        "timing_score": report.timing_score,
        "balance_score": report.balance_score,
        "body_alignment_score": report.body_alignment_score,
        "technique_score": report.technique_score,
        "motion_quality_score": report.motion_quality_score,
        "strengths": report.strengths,
        "weaknesses": report.weaknesses,
        "improvement_areas": report.improvement_areas,
        "practice_recommendations": report.practice_recommendations,
        "training_drills": report.training_drills,
        "weekly_plan": report.weekly_plan,
        "frame_markers": report.frame_markers,
        "created_at": report.created_at,
        "sport_name": None,
        "skill_name": None,
        "user_video_url": None,
        "user_video_thumbnail": None,
        "reference_video_url": None,
        "reference_video_thumbnail": None,
        "reference_label": None,
    }

    analysis = await db.get(AIAnalysis, report.analysis_id)
    if not analysis:
        return data

    sport = await db.get(Sport, analysis.sport_id)
    skill = await db.get(Skill, analysis.skill_id)
    data["sport_name"] = sport.name if sport else None
    data["skill_name"] = skill.name if skill else None

    user_video = await db.get(UserVideo, analysis.user_video_id)
    if user_video and user_video.status == "ready":
        data["user_video_url"] = media_url(playback_s3_key(user_video.s3_key))
        data["user_video_thumbnail"] = media_url(user_video.thumbnail_url)

    if analysis.mode == "library" and analysis.reference_video_id:
        ref = await db.get(ProfessionalVideo, analysis.reference_video_id)
        if ref:
            data["reference_video_url"] = media_url(playback_s3_key(ref.s3_key))
            data["reference_video_thumbnail"] = media_url(ref.thumbnail_url) if ref.thumbnail_url else None
            data["reference_label"] = ref.title
    elif analysis.comparison_video_id:
        ref = await db.get(ComparisonVideo, analysis.comparison_video_id)
        if ref and ref.status == "ready":
            data["reference_video_url"] = media_url(playback_s3_key(ref.s3_key))
            data["reference_video_thumbnail"] = media_url(ref.thumbnail_url)
            data["reference_label"] = "Player reference"

    return data


async def report_summary(db: AsyncSession, report: AIReport) -> dict:
    """Lightweight list item without coaching narrative blobs."""
    analysis = await db.get(AIAnalysis, report.analysis_id)
    sport_name = skill_name = None
    if analysis:
        sport = await db.get(Sport, analysis.sport_id)
        skill = await db.get(Skill, analysis.skill_id)
        sport_name = sport.name if sport else None
        skill_name = skill.name if skill else None
    return {
        "id": report.id,
        "analysis_id": report.analysis_id,
        "overall_score": report.overall_score,
        "ekko_score": report.overall_score,
        "similarity_score": report.similarity_score,
        "technique_score": report.technique_score,
        "sport_name": sport_name,
        "skill_name": skill_name,
        "created_at": report.created_at,
    }
