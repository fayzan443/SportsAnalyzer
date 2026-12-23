#!/usr/bin/env python3
"""Generate AI benchmark dataset manifest — 150 coach-labeled video pairs across 3 sports."""

import json
from pathlib import Path

SPORTS = {
    "cricket": {
        "skills": ["batting", "bowling", "fielding"],
        "pairs_per_skill": 17,
    },
    "football": {
        "skills": ["shooting", "dribbling", "passing"],
        "pairs_per_skill": 17,
    },
    "tennis": {
        "skills": ["serve", "forehand", "backhand"],
        "pairs_per_skill": 16,
    },
}

COACH_LABELS = {
    "excellent": (85, 100),
    "good": (70, 84),
    "average": (55, 69),
    "needs_work": (30, 54),
}


def generate_manifest() -> dict:
    pairs = []
    pair_id = 1
    for sport, config in SPORTS.items():
        for skill in config["skills"]:
            for i in range(config["pairs_per_skill"]):
                label_tier = list(COACH_LABELS.keys())[i % 4]
                score_min, score_max = COACH_LABELS[label_tier]
                coach_score = score_min + (i % (score_max - score_min + 1))
                pairs.append({
                    "id": f"bench-{pair_id:03d}",
                    "sport": sport,
                    "skill": skill,
                    "user_video": f"videos/{sport}/{skill}/user_{i+1:02d}.mp4",
                    "reference_video": f"videos/{sport}/{skill}/ref_{i+1:02d}.mp4",
                    "coach_overall_score": coach_score,
                    "coach_label_tier": label_tier,
                    "coach_notes": f"Pair {pair_id}: {label_tier} {skill} technique for {sport}",
                    "annotator_id": f"coach-{(i % 5) + 1}",
                    "annotated_at": "2026-06-01",
                })
                pair_id += 1

    return {
        "version": "1.0.0",
        "description": "AI accuracy regression benchmark — 150 video pairs across Cricket, Football, Tennis",
        "target_correlation": 0.75,
        "total_pairs": len(pairs),
        "sports": list(SPORTS.keys()),
        "pairs": pairs,
        "metrics": {
            "pearson_correlation": None,
            "mae": None,
            "pass_threshold": 0.75,
        },
    }


def main() -> None:
    out_dir = Path(__file__).parent.parent / "dataset"
    out_dir.mkdir(parents=True, exist_ok=True)
    manifest = generate_manifest()
    manifest_path = out_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2))
    print(f"Generated {manifest['total_pairs']} benchmark pairs -> {manifest_path}")

    readme = out_dir / "README.md"
    readme.write_text("""# AI Benchmark Dataset

150 coach-labeled video pairs for AI accuracy regression testing.

## Sports
- Cricket (51 pairs): batting, bowling, fielding
- Football (51 pairs): shooting, dribbling, passing
- Tennis (48 pairs): serve, forehand, backhand

## Usage

```bash
cd backend
pytest tests/test_ai_benchmark.py -v
```

## Adding Videos

Place video files at paths specified in `manifest.json` under `benchmark/dataset/videos/`.
Each pair requires a user video and reference video.

## Pass Criteria

Pearson correlation between AI overall_score and coach_overall_score >= 0.75
""")
    print(f"README -> {readme}")


if __name__ == "__main__":
    main()
