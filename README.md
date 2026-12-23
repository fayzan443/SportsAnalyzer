# EkkoU

AI-powered sports coaching — compare your performance with professional athletes using pose analysis and video comparison.

## Stack

| Layer | Technology |
|-------|------------|
| Mobile | Flutter (iOS + Android) |
| Admin | Next.js 14 + TypeScript |
| API | Python 3.12 + FastAPI |
| Database | PostgreSQL 16 (SQLite for local dev) |
| Cache/Queue | Redis 7 + Celery |
| Storage | AWS S3 (local filesystem in dev) |
| AI | MediaPipe, OpenCV, DTW (fastdtw), OpenAI GPT |

## Video comparison

1. User uploads a performance clip (or records from camera).
2. EkkoU matches it against a **Pro Library** reference video for the selected sport/skill.
3. **MediaPipe Pose** extracts 33-point body landmarks from both videos.
4. Poses are normalized (hip-centered, torso-scaled) for fair comparison.
5. **DTW (Dynamic Time Warping)** via `fastdtw` aligns the sequences and produces a similarity score.
6. Additional scores: footwork, timing, balance, alignment, technique, motion quality.
7. Optional GPT coaching narrative for the report.

## Quick Start (Windows — no Docker)

### First-time setup

```powershell
cd E:\wamp\www\sportsanalyzer
.\start.ps1
```

This installs dependencies, creates the SQLite database, seeds data, and opens API + Admin in new windows.

Seed pro reference videos (requires ffmpeg):

```powershell
cd backend
python scripts/seed_reference_videos.py
```

### Daily use (already installed)

```powershell
.\run.ps1
```

### URLs

| Service | URL |
|---------|-----|
| Public API | http://149.102.159.253/sportsanalyzer/api/v1 |
| API Health | http://149.102.159.253/sportsanalyzer/api/health |
| Local API Docs | http://localhost:8000/docs |
| Admin Panel | http://localhost/sportsanalyzer/admin/ |
| Admin Login | `admin@ekkou.com` / `Admin123!` |

### Always-on public API (no manual start)

On the Windows WAMP server for `149.102.159.253`, run **once as Administrator**:

```powershell
.\deploy\install-public-api.ps1
```

Then restart Apache from the WAMP tray. Details: `deploy/README.md`.

### Mobile app (physical phone on same Wi‑Fi)

```powershell
.\build-apk.ps1
```

Install the APK from `mobile/build/app/outputs/flutter-apk/app-release.apk`.

### Mobile app (emulator / dev)

The Flutter project is in the **`mobile/`** folder — not the repo root.

```powershell
# Option A — from repo root
.\run-mobile.ps1

# Option B — from mobile folder
cd mobile
flutter pub get
flutter run
```

For **Android emulator** (API on host machine):

```powershell
cd mobile
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/v1
```

### Google Play release (AAB)

```powershell
.\scripts\create-android-keystore.ps1   # first time only
$env:GOOGLE_SERVER_CLIENT_ID = "YOUR_WEB_CLIENT_ID.apps.googleusercontent.com"
.\scripts\create-android-keystore.ps1
.\build-aab.ps1
```

Production API: `https://ekkou.tech/sportsanalyzer/api/v1`  
Privacy policy: `https://ekkou.tech/privacy.html`  
Play Console guide: `store/google-play/PLAY-CONSOLE-WALKTHROUGH.md`

---

## Project Structure

```
sportsanalyzer/      # repo folder name (internal)
├── mobile/          # Flutter app (EkkoU)
├── admin/           # PHP admin panel (WAMP)
├── admin-next/      # Legacy Next.js admin (optional)
├── backend/         # FastAPI + Celery + AI pipeline
├── docs/            # Design system & architecture
├── benchmark/       # AI accuracy test dataset
└── infra/           # Terraform + CI/CD
```

## API

Base URL: `http://localhost:8000/v1`

See OpenAPI docs at `/docs` when the API is running.

## License

Proprietary — All rights reserved.
