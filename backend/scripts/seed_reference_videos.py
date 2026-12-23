"""Seed professional reference videos for library-mode AI comparison."""

import asyncio
import subprocess
import uuid
from pathlib import Path

from sqlalchemy import select

from app.core.config import settings
from app.core.database import async_session_factory
from app.models.sport import ProfessionalPlayer, ProfessionalVideo, Skill, Sport
from app.services.sport_catalog import LIBRARY_SPORT_SLUGS
from app.services.storage import storage_service


def _create_sample_mp4(path: Path, duration: int = 4) -> bool:
    """Generate a minimal valid MP4 using ffmpeg or OpenCV fallback."""
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        subprocess.run(
            [
                "ffmpeg", "-y", "-f", "lavfi",
                "-i", f"color=c=black:s=640x480:d={duration}",
                "-c:v", "libx264", "-pix_fmt", "yuv420p", "-t", str(duration),
                str(path),
            ],
            capture_output=True,
            timeout=60,
            check=True,
        )
        if path.exists():
            return True
    except (subprocess.CalledProcessError, FileNotFoundError, subprocess.TimeoutExpired):
        pass

    try:
        import cv2
        import numpy as np

        fps = 15
        frames = max(1, duration * fps)
        fourcc = cv2.VideoWriter_fourcc(*"mp4v")
        writer = cv2.VideoWriter(str(path), fourcc, float(fps), (640, 480))
        if not writer.isOpened():
            return False
        frame = np.zeros((480, 640, 3), dtype=np.uint8)
        for _ in range(frames):
            writer.write(frame)
        writer.release()
        return path.exists() and path.stat().st_size > 0
    except Exception:
        return False


async def seed_reference_videos() -> None:
    async with async_session_factory() as db:
        for slug in LIBRARY_SPORT_SLUGS:
            sport_result = await db.execute(select(Sport).where(Sport.slug == slug))
            sport = sport_result.scalar_one_or_none()
            if not sport:
                print(f"Skip {slug}: sport not in database")
                continue

            skills_result = await db.execute(
                select(Skill).where(Skill.sport_id == sport.id, Skill.is_active.is_(True))
            )
            skills = skills_result.scalars().all()
            if not skills:
                print(f"Skip {slug}: no active skills")
                continue

            player_result = await db.execute(
                select(ProfessionalPlayer).where(ProfessionalPlayer.sport_id == sport.id).limit(1)
            )
            player = player_result.scalar_one_or_none()
            if not player:
                player = ProfessionalPlayer(
                    sport_id=sport.id,
                    name=f"EkkoU Pro — {sport.name}",
                    is_featured=True,
                )
                db.add(player)
                await db.flush()

            for skill in skills:
                existing = await db.execute(
                    select(ProfessionalVideo).where(
                        ProfessionalVideo.sport_id == sport.id,
                        ProfessionalVideo.skill_id == skill.id,
                    )
                )
                if existing.scalar_one_or_none():
                    continue

                s3_key = f"pro-library/{slug}/{uuid.uuid4()}.mp4"
                local_path = storage_service.get_local_path(s3_key)
                if not _create_sample_mp4(local_path):
                    print(f"Skip {slug}/{skill.name}: could not generate reference video")
                    continue

                db.add(
                    ProfessionalVideo(
                        player_id=player.id,
                        sport_id=sport.id,
                        skill_id=skill.id,
                        title=f"EkkoU Reference — {skill.name}",
                        description=f"Professional reference clip for {sport.name} {skill.name} analysis",
                        s3_key=s3_key,
                        duration_seconds=4.0,
                        difficulty="intermediate",
                        is_featured=True,
                        is_active=True,
                    )
                )
                print(f"Seeded reference video: {sport.name} / {skill.name}")

        await db.commit()
        print("Reference video seed complete.")


if __name__ == "__main__":
    Path(settings.local_storage_path).mkdir(parents=True, exist_ok=True)
    asyncio.run(seed_reference_videos())
