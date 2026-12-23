# EkkoU Admin (PHP)

WAMP-friendly admin panel that talks to the FastAPI backend at `http://127.0.0.1:8000/v1`.

## Open

With WAMP Apache + the API running:

http://localhost/sportsanalyzer/admin/

Correct examples:
- http://localhost/sportsanalyzer/admin/
- http://localhost/sportsanalyzer/admin/reports.php
- http://localhost/sportsanalyzer/admin/analytics.php
- http://localhost/sportsanalyzer/admin/login.php

Do **not** open `D:\wamp\www\...` paths in the browser (that produces broken URLs like `http://localhost/D:/wamp/...`).

Or run `start-admin.bat` from the repo root (opens that URL).

## Login

- Email: `admin@ekkou.com`
- Password: `Admin123!`

## Pages

| Page | Purpose |
|------|---------|
| Dashboard | KPIs + ops health + quick links |
| Analytics | Funnel, 14-day volume, score buckets, sports/skills, failures |
| Reports | Paginated coaching report scores |
| AI Queue | Live pending/failed jobs |
| Users / Support / Library / Pricing / Prompts | Ops & content |

## Config

Edit `config.php` or set env `EKKOU_API_URL` if the API is not on `127.0.0.1:8000`.
