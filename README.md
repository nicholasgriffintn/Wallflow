# Wallflow

Native SwiftUI macOS 13+ menu-bar wallpaper rotator. Three online providers enabled on first launch, plus optional local folders. No third-party Swift packages.

## Build on macOS

```bash
./scripts/build-app.sh
open dist/Wallflow.app
```

Requires Xcode command line tools and macOS 13+. Install the resulting app in `/Applications` before enabling Launch at login. macOS compilation and runtime testing have **not** been performed in this Linux environment.

## Online sources

- **Wallhaven**: safe-for-work general wallpapers, random results, minimum 1920×1080, no key required. Queries follow selected categories. https://wallhaven.cc/help/api
- **NASA APOD**: random astronomy pictures, uses `DEMO_KEY` with public rate limits. Some APOD entries are videos and skipped. https://api.nasa.gov/
- **Wikimedia Commons**: searches image files by keyword, minimum width 1920px. Individual image licences differ; open source page for terms. https://commons.wikimedia.org/

Six curated categories are available: Nature, Space, Minimal, Architecture, Dark, and Abstract. Nature and Space are selected by default; choose multiple categories to mix wallpapers. NASA is queried only when Space is selected. Each provider can be toggled independently. Click **Refresh wallpapers** to fetch up to four images per selected category and provider (NASA fetches space images). Refresh also happens on launch and roughly every six hours during rotation. Provider failure does not stop other providers. Images cached in `~/Library/Application Support/Wallflow/Downloaded`. Downloaded wallpapers persist for offline rotation. Cache files are not automatically deleted; clear them manually from **Open wallpapers**. Network access is needed to refresh.

Provider attribution/source links are shown for images fetched in current session; after relaunch cached files remain usable but attribution metadata is not currently persisted. For Wikimedia, verify image licence and credit on linked source page before redistributing.

## Controls

Next, Previous, Pause, Shuffle, rotation interval (5 minutes to daily), optional custom image folder, optional starter images (disabled by default), launch at login. All displays receive same image. The app must remain running for rotation.

## Git

Git repo included, local commits only, no remote. Run `git log --oneline` and `git status` after extracting.

## Limitations

This is source code, not a prebuilt or notarized app. Native compilation and real provider downloads still require testing on a Mac. The NASA demo key has limited quota; use of third-party imagery is subject to each source's terms and individual image licences. Unsplash intentionally excluded due to its API rules for wallpaper-like services.
