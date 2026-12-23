# Play Console — step-by-step for EkkoU

Use this while creating your app at [Google Play Console](https://play.google.com/console).

## Step 1 — Create app

1. Click **Create app**
2. App name: `EkkoU: AI Sports Coaching`
3. Default language: **English (United States)**
4. App or game: **App**
5. Free or paid: **Free** (the $5 unlock is an in-app product)
6. Declarations: accept policies → **Create app**

## Step 2 — Store listing

**Grow → Store presence → Main store listing**

| Field | Value |
|-------|--------|
| App name | `EkkoU: AI Sports Coaching` |
| Short description | Copy from [`listing.txt`](listing.txt) |
| Full description | Copy from [`listing.txt`](listing.txt) |
| App icon | Upload `graphics/icon-512.png` |
| Feature graphic | Upload `graphics/feature-graphic-1024x500.png` |
| Phone screenshots | Upload `screenshots/01-home.png` through `05-progress.png` |
| Privacy policy URL | **`https://ekkou.tech/privacy.html`** |
| Email | `support@ekkou.com` (or your support inbox) |
| Category | **Sports** |
| Tags | sports coaching, form analysis, athlete training |

Save and continue.

## Step 3 — App content

**Policy → App content** — complete each section:

### App access
- Select: **All or some functionality is restricted**
- Add instructions: *Sign in with the test account below to use video upload and analysis.*
- Test username: `[YOUR_TEST_EMAIL]`
- Test password: `[YOUR_TEST_PASSWORD]`

### Ads
- **No, my app does not contain ads**

### Content rating
- Start questionnaire → category **Sports** / utility
- No violence, no user-generated public social feed
- Complete and apply rating

### Target audience
- **13 and over** (recommended)

### Data safety
Declare collection of:
- Email address, name (account)
- Videos (user uploads for analysis)
- Purchase history (Google Play $5 unlock)
- Device or other IDs (Google Sign-In if enabled)

Data is encrypted in transit (HTTPS). Users can request account deletion in-app.

## Step 4 — In-app product ($5 one-time)

**Monetize → Products → In-app products → Create product**

| Field | Value |
|-------|--------|
| Product ID | **`ekkou_pro_lifetime`** (must match app exactly) |
| Name | `EkkoU Pro Lifetime` |
| Description | `One-time unlock for unlimited AI video form analysis and coaching reports.` |
| Price | **USD 4.99** |
| Status | **Active** |

Product type: **One-time** (non-consumable), not a subscription.

## Step 5 — Monetization setup

**Monetize → Monetization setup**

- Complete merchant / payments profile if prompted
- Link bank account for payouts

## Step 6 — Upload AAB (Internal testing)

**Release → Testing → Internal testing → Create new release**

1. Upload: `mobile/build/app/outputs/bundle/release/app-release.aab`
2. Release name: `1.0.0 (1)`
3. Add release notes: *Initial internal test — EkkoU Pro $5 lifetime unlock*
4. Save → **Review release** → **Start rollout to Internal testing**

## Step 7 — Testers

**Release → Testing → Internal testing → Testers**

- Create email list with your Gmail + any testers
- **Settings → License testing**: add same emails for Google Play purchase testing

Install from the opt-in link on a physical Android device and test:
- Login, video analysis, $5 purchase, restore purchase, delete account
- Privacy link opens https://ekkou.tech/privacy.html

## Step 8 — Production

When Internal testing passes and Pre-launch report is clean:

**Release → Production → Create new release** → promote the tested AAB → submit for review.
