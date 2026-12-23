from datetime import datetime, timezone
from pathlib import Path
from uuid import UUID, uuid4

from fastapi import APIRouter, BackgroundTasks, Depends, File, HTTPException, Request, UploadFile
from pydantic import BaseModel, Field

from sqlalchemy import select

from sqlalchemy.ext.asyncio import AsyncSession



from app.core.database import get_db

from app.core.deps import get_current_user

from app.models.user import User

from app.models.video import ComparisonVideo, UserVideo

from app.schemas.video import PresignRequest, PresignResponse, RegisterVideoRequest, VideoResponse

from app.services.storage import storage_service

from app.services.video_media import video_to_dict

from app.workers.tasks import validate_video_task



router = APIRouter(prefix="/videos", tags=["Videos"])

CHUNK_SIZE = 5 * 1024 * 1024  # 5 MB


class MultipartInitRequest(BaseModel):
    filename: str
    content_type: str = "video/mp4"
    video_type: str = "user"
    sport_id: UUID | None = None
    skill_id: UUID | None = None
    total_size: int | None = None


class MultipartCompleteRequest(BaseModel):
    upload_id: str
    s3_key: str
    video_type: str = "user"
    original_filename: str | None = None
    mime_type: str | None = None
    sport_id: UUID | None = None
    skill_id: UUID | None = None
    duration_seconds: float | None = None
    file_size_bytes: int | None = None
    total_chunks: int = Field(ge=1)



ALLOWED_CONTENT_TYPES = {"video/mp4", "video/quicktime", "video/x-msvideo", "video/avi"}


def _enqueue_video_validation(background_tasks: BackgroundTasks, video_id: str, video_type: str) -> None:
    """Run validation after the HTTP response so mobile does not time out on ffmpeg."""

    def _run() -> None:
        try:
            validate_video_task.delay(video_id, video_type)
        except Exception:
            # Never fail registration because background processing blew up.
            pass

    background_tasks.add_task(_run)


def _as_response(video, video_type: str) -> VideoResponse:
    return VideoResponse(**video_to_dict(video, video_type=video_type))





@router.post("/presign", response_model=PresignResponse)

async def presign_upload(

    body: PresignRequest,

    user: User = Depends(get_current_user),

    db: AsyncSession = Depends(get_db),

):

    if body.content_type not in ALLOWED_CONTENT_TYPES:

        raise HTTPException(status_code=400, detail="Unsupported video format")



    prefix_map = {"user": "user-videos", "comparison": "comparison-videos", "profile": "profiles"}

    s3_key = storage_service.generate_key(prefix_map.get(body.video_type, "user-videos"), body.filename)

    upload_url = storage_service.get_presigned_upload_url(s3_key, body.content_type)



    video_id = None

    if body.video_type == "user":

        video = UserVideo(user_id=user.id, s3_key=s3_key, sport_id=body.sport_id, skill_id=body.skill_id, status="uploading")

        db.add(video)

        await db.flush()

        video_id = video.id

    elif body.video_type == "comparison":

        video = ComparisonVideo(user_id=user.id, s3_key=s3_key, sport_id=body.sport_id, skill_id=body.skill_id, status="uploading")

        db.add(video)

        await db.flush()

        video_id = video.id



    return PresignResponse(upload_url=upload_url, s3_key=s3_key, video_id=video_id)


@router.post("/multipart/init")
async def multipart_init(
    body: MultipartInitRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if body.content_type not in ALLOWED_CONTENT_TYPES:
        raise HTTPException(status_code=400, detail="Unsupported video format")
    prefix_map = {"user": "user-videos", "comparison": "comparison-videos"}
    s3_key = storage_service.generate_key(prefix_map.get(body.video_type, "user-videos"), body.filename)
    upload_id = str(uuid4())
    chunk_dir = storage_service.get_local_path(f".chunks/{upload_id}")
    chunk_dir.mkdir(parents=True, exist_ok=True)
    video_id = None
    if body.video_type == "user":
        video = UserVideo(user_id=user.id, s3_key=s3_key, sport_id=body.sport_id, skill_id=body.skill_id, status="uploading")
        db.add(video)
        await db.flush()
        video_id = video.id
    elif body.video_type == "comparison":
        video = ComparisonVideo(user_id=user.id, s3_key=s3_key, sport_id=body.sport_id, skill_id=body.skill_id, status="uploading")
        db.add(video)
        await db.flush()
        video_id = video.id
    await db.commit()
    return {
        "upload_id": upload_id,
        "s3_key": s3_key,
        "video_id": video_id,
        "chunk_size": CHUNK_SIZE,
    }


@router.put("/multipart/{upload_id}/{chunk_index}")
async def multipart_upload_chunk(
    upload_id: str,
    chunk_index: int,
    request: Request,
    user: User = Depends(get_current_user),
):
    from app.core.config import settings

    if not storage_service.use_local:
        raise HTTPException(status_code=501, detail="Chunk upload only supported with local storage in dev")
    try:
        chunk_dir = storage_service.get_local_path(f".chunks/{upload_id}")
    except ValueError:
        raise HTTPException(status_code=400, detail="Invalid upload id")
    if not chunk_dir.exists():
        raise HTTPException(status_code=404, detail="Upload session not found")
    content = await request.body()
    if not content:
        raise HTTPException(status_code=400, detail="Empty chunk")
    if len(content) > settings.max_upload_bytes:
        raise HTTPException(status_code=413, detail="Chunk exceeds max upload size")
    (chunk_dir / f"{chunk_index:05d}.part").write_bytes(content)
    return {"chunk_index": chunk_index, "bytes": len(content)}


@router.post("/multipart/complete", response_model=VideoResponse)
async def multipart_complete(
    body: MultipartCompleteRequest,
    background_tasks: BackgroundTasks,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    from app.core.config import settings

    if not storage_service.use_local:
        raise HTTPException(status_code=501, detail="Chunk merge only supported with local storage in dev")
    try:
        chunk_dir = storage_service.get_local_path(f".chunks/{body.upload_id}")
        dest = storage_service.get_local_path(body.s3_key)
    except ValueError:
        raise HTTPException(status_code=400, detail="Invalid storage key")
    if not chunk_dir.exists():
        raise HTTPException(status_code=404, detail="Upload session not found")
    dest.parent.mkdir(parents=True, exist_ok=True)
    parts = sorted(chunk_dir.glob("*.part"))
    if len(parts) != body.total_chunks:
        raise HTTPException(status_code=400, detail=f"Expected {body.total_chunks} chunks, found {len(parts)}")
    total = sum(p.stat().st_size for p in parts)
    if total > settings.max_upload_bytes:
        raise HTTPException(status_code=413, detail="Upload exceeds max size")
    with dest.open("wb") as out:
        for part in parts:
            out.write(part.read_bytes())
    for part in parts:
        part.unlink()
    chunk_dir.rmdir()

    if body.video_type == "user":
        result = await db.execute(select(UserVideo).where(UserVideo.s3_key == body.s3_key, UserVideo.user_id == user.id))
        video = result.scalar_one_or_none()
        if not video:
            raise HTTPException(status_code=404, detail="Video record not found")
        video.original_filename = body.original_filename
        video.mime_type = body.mime_type
        video.sport_id = body.sport_id
        video.skill_id = body.skill_id
        video.duration_seconds = body.duration_seconds
        video.file_size_bytes = body.file_size_bytes or dest.stat().st_size
        vid = str(video.id)
        await db.commit()
        await db.refresh(video)
        _enqueue_video_validation(background_tasks, vid, "user")
        return _as_response(video, "user")

    result = await db.execute(
        select(ComparisonVideo).where(ComparisonVideo.s3_key == body.s3_key, ComparisonVideo.user_id == user.id)
    )
    video = result.scalar_one_or_none()
    if not video:
        raise HTTPException(status_code=404, detail="Video record not found")
    video.sport_id = body.sport_id
    video.skill_id = body.skill_id
    video.file_size_bytes = body.file_size_bytes or dest.stat().st_size
    vid = str(video.id)
    await db.commit()
    await db.refresh(video)
    _enqueue_video_validation(background_tasks, vid, "comparison")
    return _as_response(video, "comparison")


@router.put("/local-upload/{s3_key:path}")
async def local_upload(s3_key: str, request: Request):
    from app.core.config import settings
    from app.services.media_tokens import verify_media_token

    if not storage_service.use_local:
        raise HTTPException(
            status_code=501,
            detail="Local upload disabled — set USE_LOCAL_STORAGE=true and restart the API",
        )
    q_token = request.query_params.get("token")
    auth = request.headers.get("Authorization") or ""
    ok = bool(q_token and verify_media_token(s3_key, q_token))
    if not ok and auth.startswith("Bearer "):
        try:
            from app.core.security import decode_token

            decode_token(auth[7:])
            ok = True
        except Exception:
            ok = False
    if not ok:
        raise HTTPException(status_code=401, detail="Signed token or auth required")
    try:
        path = storage_service.get_local_path(s3_key)
    except ValueError:
        raise HTTPException(status_code=400, detail="Invalid storage key")
    path.parent.mkdir(parents=True, exist_ok=True)
    content = await request.body()
    if not content:
        raise HTTPException(status_code=400, detail="Empty upload body")
    if len(content) > settings.max_upload_bytes:
        raise HTTPException(status_code=413, detail="Upload exceeds max size")
    path.write_bytes(content)
    return {"status": "uploaded", "s3_key": s3_key}


@router.get("/local-download/{s3_key:path}")
async def local_download(s3_key: str, request: Request):
    from fastapi.responses import FileResponse

    from app.services.media_tokens import verify_media_token

    if not storage_service.use_local:
        raise HTTPException(status_code=404)

    token = request.query_params.get("token")
    authed = bool(token and verify_media_token(s3_key, token))
    if not authed:
        auth = request.headers.get("Authorization") or ""
        if auth.startswith("Bearer "):
            try:
                from app.core.security import decode_token

                decode_token(auth[7:])
                authed = True
            except Exception:
                authed = False
    if not authed:
        raise HTTPException(status_code=401, detail="Signed token or auth required")

    try:
        path = storage_service.get_local_path(s3_key)
    except ValueError:
        raise HTTPException(status_code=400, detail="Invalid storage key")
    if not path.exists():
        raise HTTPException(status_code=404, detail="File not found")
    media_type = "image/jpeg" if s3_key.endswith(".jpg") else "video/mp4"
    return FileResponse(path, media_type=media_type)





@router.post("/user", response_model=VideoResponse)
async def register_user_video(
    body: RegisterVideoRequest,
    background_tasks: BackgroundTasks,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(UserVideo).where(UserVideo.s3_key == body.s3_key, UserVideo.user_id == user.id))
    video = result.scalar_one_or_none()
    if not video:
        video = UserVideo(user_id=user.id, s3_key=body.s3_key, status="uploading")
        db.add(video)
        await db.flush()

    video.original_filename = body.original_filename
    video.mime_type = body.mime_type
    video.sport_id = body.sport_id
    video.skill_id = body.skill_id
    video.duration_seconds = body.duration_seconds
    video.file_size_bytes = body.file_size_bytes
    video_id = str(video.id)
    await db.commit()
    await db.refresh(video)
    _enqueue_video_validation(background_tasks, video_id, "user")
    return _as_response(video, "user")


@router.post("/comparison", response_model=VideoResponse)
async def register_comparison_video(
    body: RegisterVideoRequest,
    background_tasks: BackgroundTasks,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(ComparisonVideo).where(ComparisonVideo.s3_key == body.s3_key, ComparisonVideo.user_id == user.id)
    )
    video = result.scalar_one_or_none()
    if not video:
        video = ComparisonVideo(user_id=user.id, s3_key=body.s3_key, status="uploading")
        db.add(video)
        await db.flush()

    video.sport_id = body.sport_id
    video.skill_id = body.skill_id
    video_id = str(video.id)
    await db.commit()
    await db.refresh(video)
    _enqueue_video_validation(background_tasks, video_id, "comparison")
    return _as_response(video, "comparison")





@router.get("/mine", response_model=list[VideoResponse])

async def list_my_videos(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):

    user_result = await db.execute(

        select(UserVideo).where(UserVideo.user_id == user.id, UserVideo.deleted_at.is_(None)).order_by(UserVideo.created_at.desc())

    )

    comp_result = await db.execute(

        select(ComparisonVideo).where(ComparisonVideo.user_id == user.id, ComparisonVideo.deleted_at.is_(None)).order_by(ComparisonVideo.created_at.desc())

    )

    items = [_as_response(v, "user") for v in user_result.scalars().all()]

    items += [_as_response(v, "comparison") for v in comp_result.scalars().all()]

    items.sort(key=lambda v: v.created_at or datetime.min.replace(tzinfo=timezone.utc), reverse=True)

    return items





@router.get("/user", response_model=list[VideoResponse])

async def list_user_videos(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):

    result = await db.execute(

        select(UserVideo).where(UserVideo.user_id == user.id, UserVideo.deleted_at.is_(None)).order_by(UserVideo.created_at.desc())

    )

    return [_as_response(v, "user") for v in result.scalars().all()]





@router.get("/comparison", response_model=list[VideoResponse])

async def list_comparison_videos(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):

    result = await db.execute(

        select(ComparisonVideo).where(ComparisonVideo.user_id == user.id, ComparisonVideo.deleted_at.is_(None)).order_by(ComparisonVideo.created_at.desc())

    )

    return [_as_response(v, "comparison") for v in result.scalars().all()]





@router.get("/user/{video_id}", response_model=VideoResponse)

async def get_user_video(

    video_id: UUID,

    user: User = Depends(get_current_user),

    db: AsyncSession = Depends(get_db),

):

    result = await db.execute(

        select(UserVideo).where(UserVideo.id == video_id, UserVideo.user_id == user.id, UserVideo.deleted_at.is_(None))

    )

    video = result.scalar_one_or_none()

    if not video:

        raise HTTPException(status_code=404, detail="Video not found")

    return _as_response(video, "user")





@router.get("/comparison/{video_id}", response_model=VideoResponse)

async def get_comparison_video(

    video_id: UUID,

    user: User = Depends(get_current_user),

    db: AsyncSession = Depends(get_db),

):

    result = await db.execute(

        select(ComparisonVideo).where(ComparisonVideo.id == video_id, ComparisonVideo.user_id == user.id, ComparisonVideo.deleted_at.is_(None))

    )

    video = result.scalar_one_or_none()

    if not video:

        raise HTTPException(status_code=404, detail="Video not found")

    return _as_response(video, "comparison")





@router.post("/user/{video_id}/retry", response_model=VideoResponse)
async def retry_user_video(
    video_id: UUID,
    background_tasks: BackgroundTasks,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(UserVideo).where(UserVideo.id == video_id, UserVideo.user_id == user.id, UserVideo.deleted_at.is_(None))
    )
    video = result.scalar_one_or_none()
    if not video:
        raise HTTPException(status_code=404, detail="Video not found")
    if not storage_service.file_exists(video.s3_key):
        raise HTTPException(status_code=400, detail="Video file not found on server — upload again")

    video.status = "uploading"
    video.processing_error = None
    vid = str(video.id)
    await db.commit()
    await db.refresh(video)
    _enqueue_video_validation(background_tasks, vid, "user")
    return _as_response(video, "user")





@router.delete("/{video_id}")
async def delete_video(
    video_id: UUID,
    video_type: str | None = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Soft-delete a user or comparison video owned by the current user."""
    kind = (video_type or "").lower().strip()
    if kind in ("", "user", "performance"):
        result = await db.execute(
            select(UserVideo).where(
                UserVideo.id == video_id,
                UserVideo.user_id == user.id,
                UserVideo.deleted_at.is_(None),
            )
        )
        video = result.scalar_one_or_none()
        if video:
            video.deleted_at = datetime.now(timezone.utc)
            return {"message": "Video deleted", "id": video_id, "video_type": "user"}

    if kind in ("", "comparison", "reference"):
        result = await db.execute(
            select(ComparisonVideo).where(
                ComparisonVideo.id == video_id,
                ComparisonVideo.user_id == user.id,
                ComparisonVideo.deleted_at.is_(None),
            )
        )
        video = result.scalar_one_or_none()
        if video:
            video.deleted_at = datetime.now(timezone.utc)
            return {"message": "Video deleted", "id": video_id, "video_type": "comparison"}

    raise HTTPException(status_code=404, detail="Video not found")


