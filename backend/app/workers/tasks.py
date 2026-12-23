import asyncio
import json
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path
from uuid import UUID

from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session, sessionmaker

from app.core.config import settings
from app.models.notification import Notification
from app.models.sport import ProfessionalVideo, Sport, SportScoringConfig, Skill
from app.models.subscription import Subscription
from app.models.video import AIAnalysis, AIReport, ComparisonVideo, UserVideo
from app.services.storage import storage_service
from app.services.video_processor import (
    ensure_processed_paths,
    generate_thumbnail,
    get_video_local_path,
    transcode_video,
    validate_video_file,
)
from app.workers.celery_app import celery_app

sync_engine = create_engine(
    settings.sync_database_url,
    connect_args={"check_same_thread": False} if settings.use_sqlite else {},
)
SyncSession = sessionmaker(bind=sync_engine)


def _run_async(coro, timeout_sec: float | None = 30):
    """Run async code from sync Celery tasks (works inside FastAPI's event loop)."""
    try:
        asyncio.get_running_loop()
    except RuntimeError:
        if timeout_sec is None:
            return asyncio.run(coro)

        async def _guarded():
            return await asyncio.wait_for(coro, timeout=timeout_sec)

        return asyncio.run(_guarded())
    with ThreadPoolExecutor(max_workers=1) as pool:
        future = pool.submit(asyncio.run, coro)
        return future.result(timeout=timeout_sec)


def _get_ref_video_path(db: Session, analysis: AIAnalysis) -> Path | None:
    if analysis.mode == "library" and analysis.reference_video_id:
        ref = db.get(ProfessionalVideo, analysis.reference_video_id)
        if ref:
            return _best_video_path(ref.s3_key)
    elif analysis.comparison_video_id:
        ref = db.get(ComparisonVideo, analysis.comparison_video_id)
        if ref:
            return _best_video_path(ref.s3_key)
    return None


def _best_video_path(s3_key: str) -> Path:
    base = get_video_local_path(s3_key)
    _, transcoded, _ = ensure_processed_paths(s3_key)
    if transcoded.exists() and transcoded.stat().st_size > 0:
        return transcoded
    return base


def _friendly_analysis_error(exc: BaseException | str) -> str:
    """Map raw worker exceptions to short user-facing messages."""
    text = str(exc).strip() if not isinstance(exc, str) else exc.strip()
    lower = text.lower()
    if "pose model not found" in lower or "pose_landmarker" in lower:
        return "Body-tracking model is missing on the server. Ask the admin to install MediaPipe models."
    if "mediapipe" in lower or "pose extraction failed" in lower:
        return "Body tracking failed. Re-upload clearer full-body videos and try again."
    if "could not detect enough" in lower or "enough body" in lower:
        return "Could not detect enough body movement. Film full-body with good lighting."
    if "reference video not found" in lower or "user video not found" in lower:
        return "A required video file is missing. Re-upload both clips."
    if "not ready" in lower:
        return "A video is still processing. Wait a moment, then retry."
    if "ffmpeg" in lower or "transcode" in lower:
        return "Video conversion failed. Export as MP4 and upload again."
    if "serializ" in lower or "float64" in lower or "numpy" in lower or "json" in lower:
        return "Report save hit a temporary data error. Please retry."
    if "no such file" in lower or "errno 2" in lower:
        return "Video file was not found on the server. Please re-upload."
    if "unsupported operand" in lower or ("str" in lower and "str" in lower and "-" in text):
        return "Report finishing failed due to a server data bug. Please retry analysis."
    # Never dump long Python traces into the mobile UI.
    if "traceback" in lower or text.startswith("Traceback"):
        return "Analysis failed unexpectedly. Please retry."
    return (text[:240] if text else "Analysis failed. Please try again.")


def _safe_json_dump(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, default=str))


@celery_app.task(name="app.workers.tasks.validate_video_task", bind=True, max_retries=2)
def validate_video_task(self, video_id: str, video_type: str = "user") -> dict:
    try:
        return _validate_video_impl(video_id, video_type)
    except Exception as exc:
        with SyncSession() as db:
            if video_type == "user":
                video = db.get(UserVideo, UUID(video_id))
            else:
                video = db.get(ComparisonVideo, UUID(video_id))
            if video:
                video.status = "failed"
                video.processing_error = f"Processing error: {exc}"[:500]
                db.commit()
        return {"error": str(exc)}


def _validate_video_impl(video_id: str, video_type: str = "user") -> dict:
    with SyncSession() as db:
        if video_type == "user":
            video = db.get(UserVideo, UUID(video_id))
        else:
            video = db.get(ComparisonVideo, UUID(video_id))
        if not video:
            return {"error": "Video not found"}

        local_path = get_video_local_path(video.s3_key)
        validation = validate_video_file(local_path)
        if not validation["valid"]:
            video.status = "failed"
            video.processing_error = validation.get("error", "Video validation failed")
            db.commit()
            return {"error": video.processing_error}

        _, transcoded, thumbnail = ensure_processed_paths(video.s3_key)
        if not transcoded.exists():
            if not transcode_video(local_path, transcoded):
                video.status = "failed"
                video.processing_error = "Video transcode failed"
                db.commit()
                return {"error": video.processing_error}
        if not thumbnail.exists():
            generate_thumbnail(transcoded if transcoded.exists() else local_path, thumbnail)

        video.duration_seconds = validation["duration_seconds"]
        video.file_size_bytes = validation.get("file_size_bytes")
        video.status = "ready"
        video.processing_error = None
        if thumbnail.exists():
            try:
                video.thumbnail_url = storage_service.to_storage_key(thumbnail)
            except ValueError:
                # Fallback: keep key relative to the video's folder
                video.thumbnail_url = f"{Path(video.s3_key).parent.as_posix()}/processed/{thumbnail.name}"
        db.commit()
        return {"status": "ready", "video_id": video_id}


@celery_app.task(name="app.workers.tasks.run_analysis_task", bind=True, max_retries=2, default_retry_delay=15)
def run_analysis_task(self, analysis_id: str) -> dict:
    from celery.exceptions import MaxRetriesExceededError
    from ai.pipeline import (
        AI_MODEL_VERSION,
        GPT_PROMPT_VERSION,
        generate_coaching_narrative,
        run_analysis,
    )

    try:
        return _run_analysis_impl(analysis_id, AI_MODEL_VERSION, GPT_PROMPT_VERSION, generate_coaching_narrative, run_analysis)
    except Exception as exc:
        with SyncSession() as db:
            analysis = db.get(AIAnalysis, UUID(analysis_id))
            if analysis and analysis.status not in ("completed", "failed"):
                try:
                    raise self.retry(exc=exc)
                except MaxRetriesExceededError:
                    analysis.status = "failed"
                    analysis.error_message = _friendly_analysis_error(exc)
                    db.commit()
        raise


def _run_analysis_impl(analysis_id, AI_MODEL_VERSION, GPT_PROMPT_VERSION, generate_coaching_narrative, run_analysis):
    from app.services.cache import bump_inflight

    with SyncSession() as db:
        analysis = db.get(AIAnalysis, UUID(analysis_id))
        if not analysis:
            bump_inflight(-1)
            return {"error": "Analysis not found"}

        last_saved = [0]

        def save_progress(pct: int, _stage: str = "") -> None:
            p = max(1, min(99, int(pct)))
            if p <= last_saved[0]:
                return
            last_saved[0] = p
            analysis.progress = p
            if analysis.status == "queued":
                analysis.status = "processing"
                analysis.queue_position = 0
            db.commit()

        analysis.status = "processing"
        analysis.progress = 1
        analysis.queue_position = 0
        analysis.error_message = None
        analysis.processing_started_at = datetime.now(timezone.utc)
        db.commit()

        try:
            return _run_analysis_body(
                db,
                analysis,
                analysis_id,
                AI_MODEL_VERSION,
                GPT_PROMPT_VERSION,
                generate_coaching_narrative,
                run_analysis,
                save_progress,
            )
        except Exception as e:
            analysis.status = "failed"
            analysis.error_message = _friendly_analysis_error(e)
            db.commit()
            return {"error": analysis.error_message}
        finally:
            bump_inflight(-1)


def _run_analysis_body(db, analysis, analysis_id, AI_MODEL_VERSION, GPT_PROMPT_VERSION, generate_coaching_narrative, run_analysis, save_progress):
        import time

        user_video = db.get(UserVideo, analysis.user_video_id)
        if not user_video:
            analysis.status = "failed"
            analysis.error_message = "User video not found"
            db.commit()
            return {"error": "User video not found"}

        # Brief wait if validation/transcode is still finishing.
        for _ in range(15):
            db.refresh(user_video)
            if user_video.status == "ready":
                break
            if user_video.status == "failed":
                analysis.status = "failed"
                analysis.error_message = user_video.processing_error or "Your video failed processing"
                db.commit()
                return {"error": analysis.error_message}
            time.sleep(1)
        if user_video.status != "ready":
            analysis.status = "failed"
            analysis.error_message = "Your video is still processing. Wait a moment, then retry."
            db.commit()
            return {"error": analysis.error_message}

        save_progress(3, "loading")
        user_path = _best_video_path(user_video.s3_key)
        if not user_path.exists():
            analysis.status = "failed"
            analysis.error_message = "Your video file is missing on the server. Please re-upload."
            db.commit()
            return {"error": analysis.error_message}

        ref_path = _get_ref_video_path(db, analysis)
        if not ref_path or not ref_path.exists():
            analysis.status = "failed"
            analysis.error_message = "Reference video not found. Please re-upload the reference clip."
            db.commit()
            return {"error": analysis.error_message}

        save_progress(5, "ready")

        sport = db.get(Sport, analysis.sport_id)
        skill = db.get(Skill, analysis.skill_id)
        weights = None
        joint_tolerances = None
        if sport and sport.scoring_config_id:
            config = db.get(SportScoringConfig, sport.scoring_config_id)
            if config:
                weights = config.weights
                joint_tolerances = config.joint_tolerances

        analysis.status = "generating_report"
        db.commit()

        cached_ref = None
        if analysis.mode == "library" and analysis.reference_video_id:
            ref = db.get(ProfessionalVideo, analysis.reference_video_id)
            if ref:
                try:
                    cache_key = f"poses/cache/ref/{ref.s3_key}.json"
                    cache_path = storage_service.get_local_path(cache_key)
                    if cache_path.exists():
                        cached_ref = (json.loads(cache_path.read_text()) or {}).get("reference")
                except Exception:
                    cached_ref = None

        try:
            result = run_analysis(
                user_path,
                ref_path,
                weights,
                on_progress=save_progress,
                keyframes=analysis.keyframes,
                joint_tolerances=joint_tolerances,
                cached_reference_poses=cached_ref if isinstance(cached_ref, list) else None,
            )
        except Exception as e:
            analysis.status = "failed"
            analysis.error_message = _friendly_analysis_error(f"Pose extraction failed: {e}")
            db.commit()
            return {"error": analysis.error_message}

        markers = result.frame_markers or {}
        if markers.get("error") or (
            int(markers.get("user_pose_frames") or 0) < 5
            or int(markers.get("reference_pose_frames") or 0) < 5
        ):
            analysis.status = "failed"
            analysis.error_message = _friendly_analysis_error(
                markers.get("hint")
                or markers.get("error")
                or "Could not detect enough body poses in one or both videos"
            )
            analysis.progress = 100
            db.commit()
            return {"error": analysis.error_message}

        save_progress(94, "narrative")

        try:
            narrative = _run_async(
                generate_coaching_narrative(
                    result,
                    sport.name if sport else "Sport",
                    skill.name if skill else "Skill",
                ),
                timeout_sec=12,
            )
            if not isinstance(narrative, dict) or not narrative:
                from ai.pipeline import _fallback_narrative

                narrative = _fallback_narrative(
                    {
                        "overall": result.overall_score,
                        "similarity": result.similarity_score,
                        "footwork": result.footwork_score,
                        "timing": result.timing_score,
                        "balance": result.balance_score,
                        "body_alignment": result.body_alignment_score,
                        "technique": result.technique_score,
                        "motion_quality": result.motion_quality_score,
                    },
                    sport.name if sport else "Sport",
                    skill.name if skill else "Skill",
                    (result.frame_markers or {}).get("comparison_detail") or {},
                )
        except Exception:
            from ai.pipeline import _fallback_narrative

            narrative = _fallback_narrative(
                {
                    "overall": result.overall_score,
                    "similarity": result.similarity_score,
                    "footwork": result.footwork_score,
                    "timing": result.timing_score,
                    "balance": result.balance_score,
                    "body_alignment": result.body_alignment_score,
                    "technique": result.technique_score,
                    "motion_quality": result.motion_quality_score,
                },
                sport.name if sport else "Sport",
                skill.name if skill else "Skill",
                (result.frame_markers or {}).get("comparison_detail") or {},
            )

        save_progress(96, "saving_poses")

        pose_key = f"poses/{analysis_id}.json"
        pose_path = storage_service.get_local_path(pose_key)
        try:
            _safe_json_dump(pose_path, {
                "user": result.user_poses,
                "reference": result.reference_poses,
            })
        except Exception as e:
            analysis.status = "failed"
            analysis.error_message = _friendly_analysis_error(e)
            db.commit()
            return {"error": analysis.error_message}

        # Cache library reference poses by video key for reuse across analyses
        if analysis.mode == "library" and analysis.reference_video_id:
            ref = db.get(ProfessionalVideo, analysis.reference_video_id)
            if ref:
                cache_key = f"poses/cache/ref/{ref.s3_key}.json"
                cache_path = storage_service.get_local_path(cache_key)
                if not cache_path.exists():
                    try:
                        _safe_json_dump(cache_path, {"reference": result.reference_poses})
                    except Exception:
                        pass

        report = AIReport(
            analysis_id=analysis.id,
            user_id=analysis.user_id,
            overall_score=result.overall_score,
            similarity_score=result.similarity_score,
            footwork_score=result.footwork_score,
            timing_score=result.timing_score,
            balance_score=result.balance_score,
            body_alignment_score=result.body_alignment_score,
            technique_score=result.technique_score,
            motion_quality_score=result.motion_quality_score,
            strengths=narrative.get("strengths") or [],
            weaknesses=narrative.get("weaknesses") or [],
            improvement_areas=narrative.get("improvement_areas") or [],
            practice_recommendations=narrative.get("practice_recommendations") or [],
            training_drills=narrative.get("training_drills") or [],
            weekly_plan=narrative.get("weekly_plan") or [],
            pose_data_s3_key=pose_key,
            frame_markers=markers,
            ai_model_version=AI_MODEL_VERSION,
            gpt_prompt_version=GPT_PROMPT_VERSION,
        )
        db.add(report)
        save_progress(98, "saving")
        analysis.status = "completed"
        analysis.progress = 100
        analysis.processing_completed_at = datetime.now(timezone.utc)
        analysis.worker_version = AI_MODEL_VERSION

        db.add(Notification(
            user_id=analysis.user_id,
            type="analysis_complete",
            title="Analysis Complete",
            body=f"Your {skill.name if skill else 'performance'} analysis is ready!",
            data={"analysis_id": str(analysis.id), "report_id": str(report.id)},
        ))

        from app.services.achievements import sync_check_achievements_after_analysis

        db.flush()
        try:
            # Savepoint so a streak/achievement bug cannot poison the report commit.
            with db.begin_nested():
                sync_check_achievements_after_analysis(db, analysis.user_id, report)
        except Exception:
            pass

        sub = db.execute(
            select(Subscription)
            .where(Subscription.user_id == analysis.user_id, Subscription.status.in_(["active", "trialing"]))
            .order_by(Subscription.created_at.desc())
            .limit(1)
        ).scalar_one_or_none()
        if sub:
            sub.analyses_used += 1

        db.commit()
        return {"status": "completed", "report_id": str(report.id)}
