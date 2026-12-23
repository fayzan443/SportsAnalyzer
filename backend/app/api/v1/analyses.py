import threading
from uuid import UUID

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.database import get_db
from app.core.deps import get_current_user
from app.models.user import User
from app.models.video import AIAnalysis, AIReport, ComparisonVideo, UserVideo
from app.schemas.analysis import AnalysisResponse, ReanalyzeRequest, SubmitAnalysisRequest
from app.services.cache import bump_inflight, count_inflight_analyses
from app.services.report_builder import enrich_report, report_summary
from app.services.stripe_service import check_analysis_limit
from app.workers.tasks import run_analysis_task

router = APIRouter(tags=["Analysis & Reports"])


def _dispatch_analysis_task(analysis_id: str) -> None:
    """Run analysis in a background thread so clients can poll progress while it runs."""

    def _runner() -> None:
        try:
            # Eager/local: run inline. Production with Redis: enqueue.
            if settings.celery_task_always_eager:
                run_analysis_task.apply(args=(analysis_id,))
            else:
                run_analysis_task.delay(analysis_id)
        except Exception as exc:  # noqa: BLE001 — never leave the client polling forever
            from uuid import UUID as _UUID

            from app.models.video import AIAnalysis as _AIAnalysis
            from app.services.cache import bump_inflight
            from app.workers.tasks import SyncSession, _friendly_analysis_error

            try:
                with SyncSession() as db:
                    analysis = db.get(_AIAnalysis, _UUID(analysis_id))
                    if analysis and analysis.status not in ("completed", "failed"):
                        analysis.status = "failed"
                        analysis.error_message = _friendly_analysis_error(exc)
                        db.commit()
                        bump_inflight(-1)
            except Exception:
                pass

    threading.Thread(
        target=_runner,
        daemon=True,
        name=f"analysis-{analysis_id[:8]}",
    ).start()


@router.post("/analyses", response_model=AnalysisResponse)
async def submit_analysis(
    body: SubmitAnalysisRequest,
    background_tasks: BackgroundTasks,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    allowed, msg = await check_analysis_limit(db, user)
    if not allowed:
        raise HTTPException(status_code=403, detail=msg)

    inflight = count_inflight_analyses()
    if inflight == 0:
        # Fallback to DB when Redis counter is cold
        q = await db.execute(
            select(func.count()).select_from(AIAnalysis).where(
                AIAnalysis.status.in_(("queued", "processing", "generating_report"))
            )
        )
        inflight = int(q.scalar() or 0)
    if inflight >= settings.max_concurrent_analyses:
        raise HTTPException(
            status_code=429,
            detail=f"Analysis queue is full ({settings.max_concurrent_analyses} in flight). Try again shortly.",
        )

    if body.mode == "library" and not body.reference_video_id:
        raise HTTPException(status_code=400, detail="reference_video_id required for library mode")
    if body.mode == "custom" and not body.comparison_video_id:
        raise HTTPException(status_code=400, detail="comparison_video_id required for custom mode")

    user_video = await db.get(UserVideo, body.user_video_id)
    if not user_video or user_video.user_id != user.id:
        raise HTTPException(status_code=404, detail="User video not found")
    if user_video.status != "ready":
        raise HTTPException(status_code=400, detail="User video not ready")

    if body.mode == "library" and body.reference_video_id:
        from app.models.sport import ProfessionalVideo

        ref = await db.get(ProfessionalVideo, body.reference_video_id)
        if not ref or not ref.is_active:
            raise HTTPException(status_code=404, detail="Pro reference video not found")

    if body.mode == "custom":
        comparison_video = await db.get(ComparisonVideo, body.comparison_video_id)
        if not comparison_video or comparison_video.user_id != user.id:
            raise HTTPException(status_code=404, detail="Comparison video not found")
        if comparison_video.status != "ready":
            raise HTTPException(status_code=400, detail="Comparison video not ready")

    analysis = AIAnalysis(
        user_id=user.id,
        mode=body.mode,
        user_video_id=body.user_video_id,
        reference_video_id=body.reference_video_id,
        comparison_video_id=body.comparison_video_id,
        sport_id=body.sport_id,
        skill_id=body.skill_id,
        keyframes=body.keyframes.model_dump() if body.keyframes else None,
        status="queued",
        progress=0,
        queue_position=inflight + 1,
    )
    db.add(analysis)
    await db.flush()
    analysis_id = str(analysis.id)
    await db.commit()
    bump_inflight(1)
    background_tasks.add_task(_dispatch_analysis_task, analysis_id)
    return AnalysisResponse(
        id=analysis.id,
        mode=analysis.mode,
        status=analysis.status,
        progress=analysis.progress,
        queue_position=analysis.queue_position,
        created_at=analysis.created_at,
    )


@router.get("/analyses/{analysis_id}", response_model=AnalysisResponse)
async def get_analysis(
    analysis_id: UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    analysis = await db.get(AIAnalysis, analysis_id)
    if not analysis or analysis.user_id != user.id:
        raise HTTPException(status_code=404, detail="Analysis not found")
    report_id = None
    if analysis.status == "completed":
        result = await db.execute(select(AIReport).where(AIReport.analysis_id == analysis.id))
        report = result.scalar_one_or_none()
        if report:
            report_id = report.id
    return AnalysisResponse(
        id=analysis.id,
        mode=analysis.mode,
        status=analysis.status,
        progress=analysis.progress,
        queue_position=analysis.queue_position,
        error_message=analysis.error_message,
        processing_started_at=analysis.processing_started_at,
        processing_completed_at=analysis.processing_completed_at,
        created_at=analysis.created_at,
        report_id=report_id,
    )


@router.get("/analyses", response_model=list[AnalysisResponse])
async def list_analyses(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
):
    result = await db.execute(
        select(AIAnalysis)
        .where(AIAnalysis.user_id == user.id)
        .order_by(AIAnalysis.created_at.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
    )
    analyses = result.scalars().all()
    return [
        AnalysisResponse(
            id=a.id, mode=a.mode, status=a.status, progress=a.progress, created_at=a.created_at
        )
        for a in analyses
    ]


@router.post("/analyses/{analysis_id}/retry", response_model=AnalysisResponse)
async def retry_analysis(
    analysis_id: UUID,
    background_tasks: BackgroundTasks,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    analysis = await db.get(AIAnalysis, analysis_id)
    if not analysis or analysis.user_id != user.id:
        raise HTTPException(status_code=404, detail="Analysis not found")
    # Allow retry when failed, or when stuck mid-run (client watchdog).
    if analysis.status not in ("failed", "completed", "queued", "processing", "generating_report"):
        raise HTTPException(status_code=400, detail="Analysis cannot be retried")
    analysis.status = "queued"
    analysis.progress = 0
    analysis.error_message = None
    analysis.processing_started_at = None
    analysis.processing_completed_at = None
    aid = str(analysis.id)
    await db.commit()
    bump_inflight(1)
    background_tasks.add_task(_dispatch_analysis_task, aid)
    return AnalysisResponse(
        id=analysis.id, mode=analysis.mode, status=analysis.status, progress=0, created_at=analysis.created_at
    )


@router.get("/reports/{report_id}")
async def get_report(
    report_id: UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    report = await db.get(AIReport, report_id)
    if not report or report.user_id != user.id:
        raise HTTPException(status_code=404, detail="Report not found")
    return await enrich_report(db, report)


async def _build_visual_payload(db: AsyncSession, report: AIReport) -> dict:
    import json

    enriched = await enrich_report(db, report)
    pose_data: dict = {}
    if report.pose_data_s3_key:
        from app.services.storage import storage_service

        path = storage_service.ensure_local_file(report.pose_data_s3_key)
        if path.exists():
            pose_data = json.loads(path.read_text())

    user_poses = pose_data.get("user") or []
    ref_poses = pose_data.get("reference") or []

    return {
        "frame_markers": report.frame_markers,
        "pose_data": pose_data,
        "user_video_url": enriched.get("user_video_url"),
        "reference_video_url": enriched.get("reference_video_url"),
        "reference_label": enriched.get("reference_label"),
        "has_skeleton_data": bool(user_poses and ref_poses),
        "user_pose_frames": len(user_poses),
        "reference_pose_frames": len(ref_poses),
        "dtw_alignment": (report.frame_markers or {}).get("dtw_alignment") or [],
        "worst_moments": (report.frame_markers or {}).get("worst_moments") or [],
        "frame_match_scores": (report.frame_markers or {}).get("frame_match_scores") or [],
    }


@router.get("/reports/{report_id}/visual")
async def get_report_visual(
    report_id: UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    report = await db.get(AIReport, report_id)
    if not report or report.user_id != user.id:
        raise HTTPException(status_code=404, detail="Report not found")
    return await _build_visual_payload(db, report)


@router.get("/reports/{report_id}/full")
async def get_report_full(
    report_id: UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Bundled report + visual payload (one round-trip for mobile)."""
    report = await db.get(AIReport, report_id)
    if not report or report.user_id != user.id:
        raise HTTPException(status_code=404, detail="Report not found")
    enriched = await enrich_report(db, report)
    visual = await _build_visual_payload(db, report)
    return {"report": enriched, "visual": visual}


@router.post("/reports/{report_id}/reanalyze", response_model=AnalysisResponse)
async def reanalyze_report(
    report_id: UUID,
    body: ReanalyzeRequest,
    background_tasks: BackgroundTasks,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Re-run comparison using the same user video with a new reference."""
    allowed, msg = await check_analysis_limit(db, user)
    if not allowed:
        raise HTTPException(status_code=403, detail=msg)

    report = await db.get(AIReport, report_id)
    if not report or report.user_id != user.id:
        raise HTTPException(status_code=404, detail="Report not found")
    prev = await db.get(AIAnalysis, report.analysis_id)
    if not prev:
        raise HTTPException(status_code=400, detail="Original analysis not found")

    if body.mode == "library" and not body.reference_video_id:
        raise HTTPException(status_code=400, detail="reference_video_id required")
    if body.mode == "custom" and not body.comparison_video_id:
        raise HTTPException(status_code=400, detail="comparison_video_id required")

    user_video = await db.get(UserVideo, prev.user_video_id)
    if not user_video or user_video.status != "ready":
        raise HTTPException(status_code=400, detail="Original user video not available")

    analysis = AIAnalysis(
        user_id=user.id,
        mode=body.mode,
        user_video_id=prev.user_video_id,
        reference_video_id=body.reference_video_id,
        comparison_video_id=body.comparison_video_id,
        sport_id=prev.sport_id,
        skill_id=prev.skill_id,
        keyframes=body.keyframes.model_dump() if body.keyframes else None,
        status="queued",
        progress=0,
    )
    db.add(analysis)
    await db.flush()
    analysis_id = str(analysis.id)
    await db.commit()
    background_tasks.add_task(_dispatch_analysis_task, analysis_id)
    return AnalysisResponse(
        id=analysis.id, mode=analysis.mode, status=analysis.status, progress=0, created_at=analysis.created_at
    )


@router.get("/reports/compare")
async def compare_reports(
    report_a: UUID = Query(..., alias="a"),
    report_b: UUID = Query(..., alias="b"),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    ra = await db.get(AIReport, report_a)
    rb = await db.get(AIReport, report_b)
    if not ra or not rb or ra.user_id != user.id or rb.user_id != user.id:
        raise HTTPException(status_code=404, detail="Reports not found")

    def _scores(r: AIReport) -> dict:
        return {
            "overall": r.overall_score,
            "similarity": r.similarity_score,
            "footwork": r.footwork_score,
            "timing": r.timing_score,
            "technique": r.technique_score,
        }

    sa, sb = _scores(ra), _scores(rb)
    delta = {k: round((sb.get(k) or 0) - (sa.get(k) or 0), 1) for k in sa}
    return {
        "report_a": {"id": ra.id, "created_at": ra.created_at, "scores": sa},
        "report_b": {"id": rb.id, "created_at": rb.created_at, "scores": sb},
        "delta": delta,
        "improved": delta.get("overall", 0) > 0,
    }


@router.get("/reports")
async def list_reports(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
):
    result = await db.execute(
        select(AIReport)
        .where(AIReport.user_id == user.id)
        .order_by(AIReport.created_at.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
    )
    reports = result.scalars().all()
    summaries = []
    for r in reports:
        summaries.append(await report_summary(db, r))
    return summaries
