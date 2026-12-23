# EkkoU — Google Play Store assets

Ready-to-upload graphics and listing copy for Play Console.

## Folder layout

```
store/google-play/
  graphics/
    icon-512.png                 # Hi-res icon (512×512)
    feature-graphic-1024x500.png # Required feature graphic
    feature-graphic.png          # Source / wider version
  screenshots/
    01-home.png                  # 1080×1920 phone
    02-upload.png
    03-compare.png
    04-report.png
    05-progress.png
  listing.txt                    # Title, short & full description
```

## Upload checklist (Play Console)

1. **App icon** → `graphics/icon-512.png`
2. **Feature graphic** → `graphics/feature-graphic-1024x500.png` (required)
3. **Phone screenshots** → upload all 5 files in `screenshots/` (order 01→05)
4. **Store listing** → copy text from `listing.txt`
5. **Privacy policy URL** → your live site, e.g.  
   `http://YOUR-DOMAIN/sportsanalyzer/website/privacy.html`  
   (or the production HTTPS URL once deployed)
6. **App category** → Sports / Health & Fitness (choose the best fit)
7. **Contact email** → support email you own

## Release build (AAB for Play Store)

```powershell
# From repo root — requires upload keystore (see scripts/create-android-keystore.ps1)
$env:API_BASE_URL = "https://YOUR-DOMAIN/sportsanalyzer/api/v1"
$env:GOOGLE_SERVER_CLIENT_ID = "YOUR_WEB_CLIENT_ID.apps.googleusercontent.com"
.\build-aab.ps1
```

Output: `mobile/build/app/outputs/bundle/release/app-release.aab`

## Google Sign-In (release keystore)

```powershell
.\scripts\create-android-keystore.ps1   # first time only
.\scripts\print-release-sha.ps1         # add SHA-1/SHA-256 to Google Cloud Console
```

Full Play Console steps:
- **`PLAY-CONSOLE-WALKTHROUGH.md`** — create app step-by-step
- **`PLAY-CONSOLE-INPUTS.txt`** — copy-paste values (privacy URL, product ID, SHA)
- **`CONSOLE-CHECKLIST.md`** — full checklist
- **`deploy/GOOGLE-CLOUD-SETUP.md`** — OAuth + Play billing service account

## Notes

- Screenshots are marketing mockups for listing visuals (not device captures).
- For even stronger conversion, later replace with real device screenshots from a physical phone or emulator.
- Minimum Play requirement: 2 phone screenshots; you have 5.
- Feature graphic must be exactly **1024×500**.
- One-time in-app product ID in app: **`ekkou_pro_lifetime`** ($5 lifetime unlock — create as non-consumable in Play Console).
