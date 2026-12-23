import secrets
from datetime import datetime, timedelta, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.database import get_db
from app.core.deps import get_current_user
from app.models.sharing import ReportShare, SharedReportComment
from app.models.user import User
from app.models.video import AIReport
from app.services.report_builder import enrich_report

router = APIRouter(tags=["Sharing"])


class CreateShareRequest(BaseModel):
    allow_comments: bool = True
    expires_days: int = Field(default=30, ge=1, le=365)


class ShareCommentRequest(BaseModel):
    author_name: str = Field(min_length=1, max_length=100)
    content: str = Field(min_length=1, max_length=2000)
    timestamp_sec: float | None = None


@router.post("/reports/{report_id}/share")
async def create_report_share(
    report_id: UUID,
    body: CreateShareRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    report = await db.get(AIReport, report_id)
    if not report or report.user_id != user.id:
        raise HTTPException(status_code=404, detail="Report not found")
    token = secrets.token_urlsafe(24)
    share = ReportShare(
        token=token,
        report_id=report.id,
        user_id=user.id,
        allow_comments=body.allow_comments,
        expires_at=datetime.now(timezone.utc) + timedelta(days=body.expires_days),
    )
    db.add(share)
    await db.flush()
    share_url = f"{settings.api_public_url}{settings.api_v1_prefix}/shared/{token}"
    return {"token": token, "share_url": share_url, "expires_at": share.expires_at}


@router.get("/shared/{token}")
async def get_shared_report(token: str, db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(ReportShare).where(ReportShare.token == token))
    share = result.scalar_one_or_none()
    if not share:
        raise HTTPException(status_code=404, detail="Share link not found or expired")
    if share.expires_at and share.expires_at < datetime.now(timezone.utc):
        raise HTTPException(status_code=410, detail="Share link expired")
    report = await db.get(AIReport, share.report_id)
    if not report:
        raise HTTPException(status_code=404, detail="Report not found")
    data = await enrich_report(db, report)
    data.pop("user_id", None)
    comments_result = await db.execute(
        select(SharedReportComment)
        .where(SharedReportComment.share_id == share.id)
        .order_by(SharedReportComment.created_at)
    )
    comments = comments_result.scalars().all()
    return {
        "report": data,
        "allow_comments": share.allow_comments,
        "comments": [
            {
                "id": c.id,
                "author_name": c.author_name,
                "content": c.content,
                "timestamp_sec": c.timestamp_sec,
                "created_at": c.created_at,
            }
            for c in comments
        ],
    }


@router.post("/shared/{token}/comments")
async def add_share_comment(token: str, body: ShareCommentRequest, db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(ReportShare).where(ReportShare.token == token))
    share = result.scalar_one_or_none()
    if not share:
        raise HTTPException(status_code=404, detail="Share link not found")
    if share.expires_at and share.expires_at < datetime.now(timezone.utc):
        raise HTTPException(status_code=410, detail="Share link expired")
    if not share.allow_comments:
        raise HTTPException(status_code=403, detail="Comments disabled for this share")
    comment = SharedReportComment(
        share_id=share.id,
        author_name=body.author_name,
        content=body.content,
        timestamp_sec=body.timestamp_sec,
    )
    db.add(comment)
    await db.flush()
    return {"id": comment.id, "message": "Comment added"}
