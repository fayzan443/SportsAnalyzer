# Always-on API

## Production (Google Play / mobile release)

```text
https://ekkou.tech/sportsanalyzer/api/v1
https://ekkou.tech/sportsanalyzer/api/health
```

Setup on the ekkou.tech WAMP server (Administrator PowerShell):

```powershell
.\deploy\install-ekkou-tech-api.ps1
.\scripts\verify-ekkou-tech-api.ps1
```

Copy [`production-ekkou-tech.env.example`](production-ekkou-tech.env.example) → `backend/.env` and configure SSL using [`ekkou-tech-apache.conf`](ekkou-tech-apache.conf).

## Legacy dev server (`149.102.159.253`)

```text
http://149.102.159.253/sportsanalyzer/api/v1
```

The PHP gateway (`../api/proxy.php`) proxies `/sportsanalyzer/api/*` → FastAPI `127.0.0.1:8000`, so **port 8000 does not need to be public**.

## On the Windows WAMP server

1. Put this project at `D:\wamp\www\sportsanalyzer` (include the `api/` folder).
2. Keep FastAPI running:

```powershell
.\install-api-service.ps1
```

3. Health checks:

```text
http://127.0.0.1:8000/health
http://127.0.0.1/sportsanalyzer/api/health
http://149.102.159.253/sportsanalyzer/api/health
```

## Mobile

Rebuild the APK so it uses the gateway URL:

```powershell
.\build-apk.ps1
```

Or on the Register screen → **API SERVER** → **USE PUBLIC SERVER**.
