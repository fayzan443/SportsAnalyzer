"""Download MediaPipe pose landmarker model for the AI pipeline."""

from pathlib import Path
import urllib.request

MODEL_URL = (
    "https://storage.googleapis.com/mediapipe-models/pose_landmarker/"
    "pose_landmarker_lite/float16/1/pose_landmarker_lite.task"
)
DEST = Path(__file__).resolve().parent.parent / "ai" / "models" / "pose_landmarker_lite.task"


def main() -> None:
    DEST.parent.mkdir(parents=True, exist_ok=True)
    if DEST.exists() and DEST.stat().st_size > 1_000_000:
        print(f"Model already exists: {DEST}")
        return
    print(f"Downloading pose model to {DEST} ...")
    urllib.request.urlretrieve(MODEL_URL, DEST)
    print("Done.")


if __name__ == "__main__":
    main()
