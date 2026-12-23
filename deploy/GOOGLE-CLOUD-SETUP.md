# Google Cloud setup — Sign-In + Play purchase verification

## 1. Google Sign-In (mobile app)

### Create OAuth clients

Google Cloud Console → **APIs & Services → Credentials**

1. **Web application** client
   - Copy Client ID → use as `GOOGLE_SERVER_CLIENT_ID` when running `build-aab.ps1`
   - Copy same value → `GOOGLE_CLIENT_ID` in server `backend/.env`

2. **Android** client
   - Package name: `com.sportsanalyzer.sportsanalyzer`
   - SHA-1 and SHA-256 from release keystore:
     ```powershell
     .\scripts\print-release-sha.ps1
     ```
   - Add both fingerprints to the Android OAuth client

### Build mobile with Web client ID

```powershell
$env:GOOGLE_SERVER_CLIENT_ID = "123456789-xxxx.apps.googleusercontent.com"
.\build-aab.ps1
```

---

## 2. Google Play purchase verification (backend)

Required so the $5 one-time purchase unlocks the user on your server.

### Enable API

Google Cloud Console → **APIs & Services → Library**

- Enable **Google Play Android Developer API**

### Service account

1. **IAM & Admin → Service Accounts → Create**
2. Name: `ekkou-play-billing`
3. Create key → JSON → save securely (never commit to git)

### Link to Play Console

Play Console → **Setup → API access**

1. Link the Google Cloud project
2. Grant the service account **Admin (all permissions)** or at minimum financial/view + manage orders
3. Click **Grant access** / **Invite user**

### Server configuration

In `backend/.env`:

```env
GOOGLE_PLAY_PACKAGE_NAME=com.sportsanalyzer.sportsanalyzer
GOOGLE_PLAY_PRODUCT_ID=ekkou_pro_lifetime
GOOGLE_PLAY_SERVICE_ACCOUNT_FILE=D:/secure/ekkou-play-service-account.json
APP_ENV=production
```

Restart the API service after updating `.env`.

### Verify

After a test purchase on Internal testing, check API logs for `POST /subscriptions/google/verify` returning 200.

---

## Checklist

- [ ] Web OAuth client ID in `build-aab.ps1` and `GOOGLE_CLIENT_ID` on server
- [ ] Android OAuth client with release SHA-1 + SHA-256
- [ ] Google Play Android Developer API enabled
- [ ] Service account JSON on server + linked in Play Console API access
- [ ] In-app product `ekkou_pro_lifetime` active in Play Console
