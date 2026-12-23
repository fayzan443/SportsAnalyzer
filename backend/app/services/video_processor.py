import json
import os
import shutil
import subprocess
from pathlib import Path

from app.core.config import settings
from app.services.storage import storage_service

ALLOWED_MIME = {"video/mp4", "video/quicktime", "video/x-msvideo", "video/avi"}
MAX_DURATION_SECONDS = 120

_BUNDLED_FFMPEG_DIR = Path(__file__).resolve().parents[2] / "tools" / "ffmpeg" / "bin"


def _candidate_bin_dirs() -> list[Path]:
    dirs: list[Path] = [_BUNDLED_FFMPEG_DIR]
    env_bin = (os.environ.get("FFMPEG_BIN") or "").strip()
    if env_bin:
        dirs.append(Path(env_bin))
    # Common winget / manual installs on Windows
    local = Path(os.environ.get("LOCALAPPDATA", ""))
    prog = Path(os.environ.get("ProgramFiles", r"C:\Program Files"))
    prog86 = Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)"))
    for base in (
        Path(r"C:\ffmpeg\bin"),
        prog / "ffmpeg" / "bin",
        prog86 / "ffmpeg" / "bin",
        local / "Microsoft" / "WinGet" / "Links",
        local / "Microsoft" / "WinGet" / "Packages",
    ):
        if not base.exists():
            continue
        if base.name.lower() == "packages":
            # winget package layout: Gyan.FFmpeg_*/ffmpeg-*/bin/ffmpeg.exe
            for exe in base.glob("Gyan.FFmpeg*/ffmpeg*/bin"):
                dirs.append(exe)
            for exe in base.glob("Gyan.FFmpeg*/bin"):
                dirs.append(exe)
        else:
            dirs.append(base)
    return dirs


def _resolve_tool(name: str) -> str | None:
    path = shutil.which(name)
    if path:
        return path
    ext = ".exe" if os.name == "nt" and Path(name).suffix == "" else ""
    filename = f"{name}{ext}"
    for folder in _candidate_bin_dirs():
        candidate = folder / filename
        if candidate.is_file():
            return str(candidate)
    return None


def _ffmpeg_available() -> bool:
    return _resolve_tool("ffmpeg") is not None and _resolve_tool("ffprobe") is not None


def ffmpeg_status() -> dict:
    """Diagnostic payload for /health and startup logs."""
    ffmpeg = _resolve_tool("ffmpeg")
    ffprobe = _resolve_tool("ffprobe")
    return {
        "ffmpeg": ffmpeg,
        "ffprobe": ffprobe,
        "available": bool(ffmpeg and ffprobe),
    }

def _validate_with_ffprobe(local_path: Path) -> dict | None:
    try:
        result = subprocess.run(
            [
                _resolve_tool("ffprobe"), "-v", "quiet", "-print_format", "json",
                "-show_format", "-show_streams", str(local_path),
            ],
            capture_output=True,
            text=True,
            timeout=30,
        )
        if result.returncode != 0:
            return None
        probe = json.loads(result.stdout)
    except (subprocess.TimeoutExpired, json.JSONDecodeError, FileNotFoundError):
        return None

    video_streams = [s for s in probe.get("streams", []) if s.get("codec_type") == "video"]
    if not video_streams:
        return {"valid": False, "error": "No video stream found"}

    duration = float(probe.get("format", {}).get("duration", 0))
    if duration <= 0:
        return {"valid": False, "error": "Invalid duration"}
    if duration > MAX_DURATION_SECONDS:
        return {"valid": False, "error": f"Video exceeds {MAX_DURATION_SECONDS}s limit"}

    stream = video_streams[0]
    return {
        "valid": True,
        "duration_seconds": duration,
        "width": stream.get("width"),
        "height": stream.get("height"),
        "codec": stream.get("codec_name"),
        "file_size_bytes": int(probe.get("format", {}).get("size", 0)) or local_path.stat().st_size,
    }


def _validate_with_opencv(local_path: Path) -> dict:
    try:
        import cv2
    except ImportError:
        return {
            "valid": False,
            "error": (
                "Video validation failed — ffmpeg/ffprobe not found by the API process "
                "(restart START-API-HERE.cmd in a NEW window after winget install), "
                "or pip install opencv-python-headless"
            ),
        }

    cap = cv2.VideoCapture(str(local_path))
    if not cap.isOpened():
        return {"valid": False, "error": "Invalid video file — could not read video frames"}

    fps = float(cap.get(cv2.CAP_PROP_FPS) or 30.0)
    frame_count = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
    width = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH) or 0)
    height = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT) or 0)
    duration = frame_count / fps if fps > 0 and frame_count > 0 else 0.0

    if duration <= 0:
        # Some codecs don't report frame count — read until failure (cap at 5s scan)
        read = 0
        while read < int(fps * 5):
            ok, _ = cap.read()
            if not ok:
                break
            read += 1
        duration = read / fps if fps > 0 and read > 0 else 0.0

    cap.release()

    if duration <= 0:
        return {"valid": False, "error": "Invalid duration — video appears empty or unsupported"}
    if duration > MAX_DURATION_SECONDS:
        return {"valid": False, "error": f"Video exceeds {MAX_DURATION_SECONDS}s limit"}

    return {
        "valid": True,
        "duration_seconds": round(duration, 2),
        "width": width or None,
        "height": height or None,
        "codec": "opencv",
        "file_size_bytes": local_path.stat().st_size,
    }


def validate_video_file(local_path: Path) -> dict:
    if not local_path.exists():
        return {"valid": False, "error": "File not found"}

    if local_path.stat().st_size == 0:
        return {"valid": False, "error": "Uploaded file is empty"}

    if _ffmpeg_available():
        result = _validate_with_ffprobe(local_path)
        if result is not None:
            return result

    return _validate_with_opencv(local_path)


def transcode_video(input_path: Path, output_path: Path) -> bool:
    output_path.parent.mkdir(parents=True, exist_ok=True)

    if _ffmpeg_available():
        try:
            result = subprocess.run(
                [
                    _resolve_tool("ffmpeg"), "-y", "-i", str(input_path),
                    "-vf", "scale=-2:720",
                    "-c:v", "libx264", "-preset", "fast", "-crf", "23",
                    "-c:a", "aac", "-b:a", "128k",
                    "-movflags", "+faststart",
                    str(output_path),
                ],
                capture_output=True,
                timeout=300,
            )
            if result.returncode == 0 and output_path.exists():
                return True
        except (subprocess.TimeoutExpired, FileNotFoundError):
            pass

    # Dev fallback: use original file for AI pipeline when ffmpeg is unavailable
    try:
        shutil.copy2(input_path, output_path)
        return output_path.exists() and output_path.stat().st_size > 0
    except OSError:
        return False


def generate_thumbnail(video_path: Path, thumbnail_path: Path, time_sec: float = 1.0) -> bool:
    thumbnail_path.parent.mkdir(parents=True, exist_ok=True)

    if _ffmpeg_available():
        try:
            result = subprocess.run(
                [
                    _resolve_tool("ffmpeg"), "-y", "-ss", str(time_sec), "-i", str(video_path),
                    "-vframes", "1", "-q:v", "2", str(thumbnail_path),
                ],
                capture_output=True,
                timeout=30,
            )
            if result.returncode == 0 and thumbnail_path.exists():
                return True
        except (subprocess.TimeoutExpired, FileNotFoundError):
            pass

    try:
        import cv2

        cap = cv2.VideoCapture(str(video_path))
        if not cap.isOpened():
            return False
        cap.set(cv2.CAP_PROP_POS_MSEC, time_sec * 1000)
        ok, frame = cap.read()
        if not ok:
            cap.set(cv2.CAP_PROP_POS_FRAMES, 0)
            ok, frame = cap.read()
        cap.release()
        if ok and frame is not None:
            return bool(cv2.imwrite(str(thumbnail_path), frame))
    except Exception:
        pass
    return False


def get_video_local_path(s3_key: str) -> Path:
    return storage_service.ensure_local_file(s3_key)


def ensure_processed_paths(s3_key: str) -> tuple[Path, Path, Path]:
    base = storage_service.get_local_path(s3_key)
    processed_dir = base.parent / "processed"
    processed_dir.mkdir(parents=True, exist_ok=True)
    stem = base.stem
    transcoded = processed_dir / f"{stem}_720p.mp4"
    thumbnail = processed_dir / f"{stem}_thumb.jpg"
    return base, transcoded, thumbnail
