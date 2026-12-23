from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.database import get_db
from app.core.deps import get_current_user, require_roles
from app.models.sharing import UserFavoriteVideo
from app.models.sport import ProfessionalPlayer, ProfessionalVideo, Skill, Sport
from app.models.user import User
from app.services.storage import storage_service

router = APIRouter(prefix="/library", tags=["Library"])
admin_router = APIRouter(prefix="/admin/library", tags=["Admin Library"])

ALLOWED_CONTENT_TYPES = {"video/mp4", "video/quicktime", "video/x-msvideo", "video/avi"}


class AdminProVideoPresignRequest(BaseModel):
    filename: str
    content_type: str = "video/mp4"
    sport_id: UUID


class AdminProVideoRegisterRequest(BaseModel):
    s3_key: str
    title: str
    sport_id: UUID
    skill_id: UUID
    player_name: str | None = Field(None, max_length=100)
    description: str | None = None
    duration_seconds: float | None = None
    is_featured: bool = False


class AdminBulkVideoItem(BaseModel):
    s3_key: str
    title: str
    sport_id: UUID
    skill_id: UUID
    player_name: str | None = None
    description: str | None = None
    duration_seconds: float | None = None
    is_featured: bool = False


class AdminBulkRegisterRequest(BaseModel):
    videos: list[AdminBulkVideoItem] = Field(min_length=1, max_length=50)


@router.get("/favorites")
async def list_favorites(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(ProfessionalVideo, UserFavoriteVideo.created_at)
        .join(UserFavoriteVideo, UserFavoriteVideo.video_id == ProfessionalVideo.id)
        .where(UserFavoriteVideo.user_id == user.id)
        .order_by(UserFavoriteVideo.created_at.desc())
    )
    return [
        {"id": v.id, "title": v.title, "thumbnail_url": v.thumbnail_url, "favorited_at": fav_at}
        for v, fav_at in result.all()
    ]


@router.post("/favorites/{video_id}")
async def add_favorite(video_id: UUID, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    video = await db.get(ProfessionalVideo, video_id)
    if not video or not video.is_active:
        raise HTTPException(status_code=404, detail="Video not found")
    exists = await db.scalar(
        select(UserFavoriteVideo).where(UserFavoriteVideo.user_id == user.id, UserFavoriteVideo.video_id == video_id)
    )
    if not exists:
        db.add(UserFavoriteVideo(user_id=user.id, video_id=video_id))
    return {"message": "Added to favorites"}


@router.delete("/favorites/{video_id}")
async def remove_favorite(video_id: UUID, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(UserFavoriteVideo).where(UserFavoriteVideo.user_id == user.id, UserFavoriteVideo.video_id == video_id)
    )
    fav = result.scalar_one_or_none()
    if fav:
        await db.delete(fav)
    return {"message": "Removed from favorites"}


@router.get("/leaderboard")
async def library_leaderboard(skill_id: UUID, db: AsyncSession = Depends(get_db)):
    from app.models.video import AIReport, AIAnalysis
    from app.models.user import User as UserModel
    from sqlalchemy import func

    result = await db.execute(
        select(func.max(AIReport.overall_score), UserModel.name)
        .join(AIAnalysis, AIReport.analysis_id == AIAnalysis.id)
        .join(UserModel, AIReport.user_id == UserModel.id)
        .where(AIAnalysis.skill_id == skill_id)
        .group_by(AIReport.user_id, UserModel.name)
        .order_by(func.max(AIReport.overall_score).desc())
        .limit(20)
    )
    return [
        {"rank": i + 1, "score": row[0], "name": (row[1] or "Athlete")[:1] + "***"}
        for i, row in enumerate(result.all())
    ]


@router.get("/sports")
async def list_sports(db: AsyncSession = Depends(get_db)):
    from app.services.cache import cache_get, cache_set
    from app.core.config import settings

    cached = cache_get("catalog:sports")
    if cached is not None:
        return cached
    result = await db.execute(select(Sport).where(Sport.is_active.is_(True)).order_by(Sport.sort_order))
    sports = result.scalars().all()
    payload = [{"id": s.id, "name": s.name, "slug": s.slug, "icon_url": s.icon_url} for s in sports]
    cache_set("catalog:sports", payload, settings.catalog_cache_ttl_seconds)
    return payload


@router.get("/skills")
async def list_skills(sport_id: UUID, db: AsyncSession = Depends(get_db)):
    from app.services.cache import cache_get, cache_set
    from app.core.config import settings

    key = f"catalog:skills:{sport_id}"
    cached = cache_get(key)
    if cached is not None:
        return cached
    result = await db.execute(select(Skill).where(Skill.sport_id == sport_id, Skill.is_active.is_(True)))
    skills = result.scalars().all()
    payload = [{"id": s.id, "name": s.name, "slug": s.slug, "difficulty_level": s.difficulty_level} for s in skills]
    cache_set(key, payload, settings.catalog_cache_ttl_seconds)
    return payload


@router.get("/videos")
async def list_videos(
    sport_id: UUID | None = None,
    skill_id: UUID | None = None,
    search: str | None = None,
    featured: bool | None = None,
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(ProfessionalVideo)
        .options(selectinload(ProfessionalVideo.player))
        .where(ProfessionalVideo.is_active.is_(True))
    )
    if sport_id:
        query = query.where(ProfessionalVideo.sport_id == sport_id)
    if skill_id:
        query = query.where(ProfessionalVideo.skill_id == skill_id)
    if featured:
        query = query.where(ProfessionalVideo.is_featured.is_(True))
    if search:
        query = query.where(ProfessionalVideo.title.ilike(f"%{search}%"))

    query = query.order_by(ProfessionalVideo.created_at.desc()).offset((page - 1) * page_size).limit(page_size)
    result = await db.execute(query)
    videos = result.scalars().all()
    return [
        {
            "id": v.id,
            "title": v.title,
            "description": v.description,
            "player_name": v.player.name if v.player else None,
            "thumbnail_url": v.thumbnail_url,
            "duration_seconds": v.duration_seconds,
            "difficulty": v.difficulty,
            "is_featured": v.is_featured,
            "tags": v.tags,
        }
        for v in videos
    ]


@router.get("/videos/{video_id}")
async def get_video(video_id: UUID, db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(ProfessionalVideo)
        .options(selectinload(ProfessionalVideo.player))
        .where(ProfessionalVideo.id == video_id)
    )
    video = result.scalar_one_or_none()
    if not video:
        raise HTTPException(status_code=404, detail="Video not found")
    stream_url = storage_service.get_presigned_download_url(video.s3_key)
    return {
        "id": video.id,
        "title": video.title,
        "description": video.description,
        "player": {"name": video.player.name if video.player else None},
        "stream_url": stream_url,
        "thumbnail_url": video.thumbnail_url,
        "duration_seconds": video.duration_seconds,
    }


@router.get("/recommended")
async def recommended_videos(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(ProfessionalVideo)
        .where(ProfessionalVideo.is_active.is_(True), ProfessionalVideo.is_featured.is_(True))
        .limit(10)
    )
    videos = result.scalars().all()
    return [{"id": v.id, "title": v.title, "thumbnail_url": v.thumbnail_url} for v in videos]


@admin_router.post("/videos/presign")
async def admin_presign_upload(
    body: AdminProVideoPresignRequest,
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    if body.content_type not in ALLOWED_CONTENT_TYPES:
        raise HTTPException(status_code=400, detail="Unsupported video format")
    sport = await db.get(Sport, body.sport_id)
    if not sport:
        raise HTTPException(status_code=404, detail="Sport not found")
    s3_key = storage_service.generate_key(f"pro-library/{sport.slug}", body.filename)
    upload_url = storage_service.get_presigned_upload_url(s3_key, body.content_type)
    return {"upload_url": upload_url, "s3_key": s3_key}


@admin_router.post("/videos")
async def admin_register_video(
    body: AdminProVideoRegisterRequest,
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    sport = await db.get(Sport, body.sport_id)
    skill = await db.get(Skill, body.skill_id)
    if not sport or not skill or skill.sport_id != sport.id:
        raise HTTPException(status_code=400, detail="Invalid sport or skill")

    player_name = body.player_name or f"EkkoU Pro — {sport.name}"
    player_result = await db.execute(
        select(ProfessionalPlayer).where(ProfessionalPlayer.sport_id == sport.id, ProfessionalPlayer.name == player_name).limit(1)
    )
    player = player_result.scalar_one_or_none()
    if not player:
        player = ProfessionalPlayer(sport_id=sport.id, name=player_name, is_featured=True)
        db.add(player)
        await db.flush()

    video = ProfessionalVideo(
        player_id=player.id,
        sport_id=sport.id,
        skill_id=skill.id,
        title=body.title,
        description=body.description,
        s3_key=body.s3_key,
        duration_seconds=body.duration_seconds,
        difficulty="intermediate",
        is_featured=body.is_featured,
        is_active=True,
        uploaded_by=user.id,
    )
    db.add(video)
    await db.commit()
    await db.refresh(video)
    return {"id": video.id, "title": video.title, "s3_key": video.s3_key}


@admin_router.post("/videos/bulk")
async def admin_bulk_register(
    body: AdminBulkRegisterRequest,
    user: User = Depends(require_roles("admin", "super_admin")),
    db: AsyncSession = Depends(get_db),
):
    created = []
    for item in body.videos:
        sport = await db.get(Sport, item.sport_id)
        skill = await db.get(Skill, item.skill_id)
        if not sport or not skill:
            continue
        player_name = item.player_name or f"EkkoU Pro — {sport.name}"
        player_result = await db.execute(
            select(ProfessionalPlayer).where(ProfessionalPlayer.sport_id == sport.id, ProfessionalPlayer.name == player_name).limit(1)
        )
        player = player_result.scalar_one_or_none()
        if not player:
            player = ProfessionalPlayer(sport_id=sport.id, name=player_name, is_featured=True)
            db.add(player)
            await db.flush()
        video = ProfessionalVideo(
            player_id=player.id,
            sport_id=sport.id,
            skill_id=skill.id,
            title=item.title,
            description=item.description,
            s3_key=item.s3_key,
            duration_seconds=item.duration_seconds,
            difficulty="intermediate",
            is_featured=item.is_featured,
            is_active=True,
            uploaded_by=user.id,
        )
        db.add(video)
        await db.flush()
        created.append({"id": video.id, "title": video.title})
    await db.commit()
    return {"created": created, "count": len(created)}
