# API gateway (PHP → FastAPI)

Mobile / admin use:

```text
http://YOUR_HOST/sportsanalyzer/api/v1
```

Files:

- `api/.htaccess` — rewrite all paths to `proxy.php`
- `api/proxy.php` — forwards to `http://127.0.0.1:8000`

Requirements on the server:

1. This `sportsanalyzer` folder under WAMP `www`
2. FastAPI always running (`.\run-api-service.ps1` or `.\install-api-service.ps1`)
3. PHP `curl` extension enabled

Health check:

```text
http://YOUR_HOST/sportsanalyzer/api/health
```
