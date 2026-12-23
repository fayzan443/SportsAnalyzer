# Google Play policy — September 30, 2026

Effective **September 30, 2026**, Google requires:

## 1. Play Console requirements (developer account)

Complete in [Play Console](https://play.google.com/console) — **not in app code**:

- [ ] Verified developer account (legal name, address, contact email/phone)
- [ ] Privacy policy URL: **https://ekkou.tech/privacy.html**
- [ ] Data safety form completed (match in-app **Privacy & Data** screen)
- [ ] Demo login for reviewers (App access section)
- [ ] Register package **`com.sportsanalyzer.sportsanalyzer`** for Android developer verification

EkkoU is Sports / coaching — **Personal** developer account is OK (not financial/health/VPN/government).

## 2. Android developer verification

- Apps on Google Play are auto-registered for most developers
- Check **Play Console Home** → register any unregistered apps
- Release signing key SHA must match Play App Signing upload key

## 3. In-app compliance (implemented in EkkoU)

| Requirement | App location |
|-------------|--------------|
| Privacy policy link | Register, Login, Account Settings, Privacy & Data |
| Terms of service link | Register, Account Settings, Privacy & Data |
| Account deletion | Profile → Account Settings → Delete account |
| Camera/gallery disclosure | Shown before first video record or gallery pick |
| Data collection transparency | Profile → Privacy & Data |
| One-time purchase via Play Billing | Profile → EkkoU Pro |
| Medical disclaimer | Analysis report screen |

## 4. Data safety form (Play Console)

Declare collection of:

- **Personal info:** Name, email
- **Photos and videos:** User-uploaded training clips
- **App activity:** Analysis scores (optional)
- **Financial info:** Purchase history (Google Play)
- **Device or other IDs:** Only if Google Sign-In enabled

Data encrypted in transit (HTTPS). Users can request deletion via in-app account delete.

## 5. After code changes

Rebuild and upload new AAB:

```powershell
.\build-aab.ps1
```

Bump `version:` in `mobile/pubspec.yaml` before each Play upload.
