"""Export EkkoU Play Store screenshots from HTML mockups."""
from __future__ import annotations

from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parent
MOCKUP = ROOT / "mockups" / "screens.html"
SHOTS = ROOT / "screenshots"
GRAPHICS = ROOT / "graphics"

SCREENS = [
    ("home", "01-home.png", 1080, 1920),
    ("upload", "02-upload.png", 1080, 1920),
    ("compare", "03-compare.png", 1080, 1920),
    ("report", "04-report.png", 1080, 1920),
    ("progress", "05-progress.png", 1080, 1920),
    ("feature", "feature-graphic-1024x500.png", 1024, 500),
]


def main() -> None:
    SHOTS.mkdir(parents=True, exist_ok=True)
    GRAPHICS.mkdir(parents=True, exist_ok=True)
    uri = MOCKUP.resolve().as_uri()

    with sync_playwright() as p:
        # Use installed Chrome to avoid downloading Playwright Chromium.
        browser = p.chromium.launch(channel="chrome", headless=True)
        for screen, filename, w, h in SCREENS:
            page = browser.new_page(viewport={"width": w, "height": h}, device_scale_factor=1)
            page.goto(f"{uri}?screen={screen}", wait_until="networkidle")
            page.wait_for_timeout(600)
            out = GRAPHICS / filename if screen == "feature" else SHOTS / filename
            page.screenshot(path=str(out), type="png", full_page=False)
            print(f"wrote {out} ({w}x{h})")
            page.close()
        browser.close()


if __name__ == "__main__":
    main()
