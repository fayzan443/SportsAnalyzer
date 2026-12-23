# AI Benchmark Dataset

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
