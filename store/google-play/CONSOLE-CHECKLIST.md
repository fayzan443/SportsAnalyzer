# Google Play Console — EkkoU release checklist

Complete these steps in [Google Play Console](https://play.google.com/console) before promoting to Production.

## 1. Developer account

- [ ] Pay the one-time $25 registration fee
- [ ] Complete identity verification

## 2. Create the app

- [ ] Package name: `com.sportsanalyzer.sportsanalyzer` (must match the AAB)
- [ ] Default language: English

## 3. Store listing

Upload assets from this folder:

| Field | File / source |
|-------|----------------|
| App icon | `graphics/icon-512.png` |
| Feature graphic | `graphics/feature-graphic-1024x500.png` |
| Phone screenshots | `screenshots/01-home.png` … `05-progress.png` |
| Title, descriptions | `listing.txt` |
| Privacy policy URL | **`https://ekkou.tech/privacy.html`** |
| Contact email | `support@ekkou.com` |
| Category | Sports |

## 4. App content

- [ ] **App access** — provide test login (email + password) for reviewers
- [ ] **Ads** — declare whether the app contains ads (EkkoU: No)
- [ ] **Content rating** — complete IARC questionnaire
- [ ] **Target audience** — 13+ recommended for Play; update if you target younger users
- [ ] **Data safety** — declare: email, name, videos, device IDs (Google Sign-In), purchase history

## 5. In-app product (required for paid launch)

- [ ] Enable **Payments profile** and link merchant account
- [ ] Create **one-time in-app product** (not subscription) ID: **`ekkou_pro_lifetime`**
- [ ] Set price to **$4.99 USD** (Play may show as ~$5 depending on region/tax)
- [ ] Product type: **Non-consumable** (lifetime unlock)
- [ ] Activate the product and add license testers for internal testing

## 6. Google Sign-In

- [ ] Run `scripts/print-release-sha.ps1` after creating the upload keystore
- [ ] Add SHA-1 and SHA-256 to Google Cloud → OAuth → Android client
- [ ] Package: `com.sportsanalyzer.sportsanalyzer`

## 7. Backend (Google Play verification)

- [ ] Create a Google Cloud service account with **Google Play Android Developer** role
- [ ] Download JSON key → set `GOOGLE_PLAY_SERVICE_ACCOUNT_FILE` on the API server
- [ ] Enable **Google Play Android Developer API** in Google Cloud

## 8. Build and upload

```powershell
# Set production URLs and OAuth client before building
$env:API_BASE_URL = "https://YOUR-DOMAIN/sportsanalyzer/api/v1"
$env:GOOGLE_SERVER_CLIENT_ID = "YOUR_WEB_CLIENT_ID.apps.googleusercontent.com"
.\build-aab.ps1
```

- [ ] Upload `mobile/build/app/outputs/bundle/release/app-release.aab` to **Internal testing**
- [ ] Test: sign-in, video upload, one-time purchase, restore purchase, account deletion
- [ ] Promote to **Closed testing** → **Production** when ready

## 9. Pre-launch report

- [ ] Review Pre-launch report for crashes and policy issues
- [ ] Fix any blocking issues before Production release
