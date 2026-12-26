# Wallflow

Native macOS menu bar wallpaper rotator. SwiftUI + AppKit, no external dependencies. macOS 13+.

## Build

Install Xcode and command line tools. From Terminal:

```bash
cd Wallflow
./scripts/build-app.sh
open dist/Wallflow.app
```

Move `dist/Wallflow.app` to `/Applications` before enabling **Launch at login**. Rebuild after source changes. No Xcode project needed: Swift Package Manager builds the executable.

## Use

Click photo icon in menu bar. Use Next/Previous/Pause, set rotation interval, toggle Shuffle, and choose **Add folder…** for your own images. Starter wallpapers are included. Supported extensions: JPG, JPEG, PNG, HEIC, TIFF, WEBP (depending on macOS image decoding). Custom folder is saved between launches. All connected displays get same image.

The app runs while open; quitting stops rotation. Timer checks every 10 seconds. The first change is manual (Next), then automatic changes start at chosen interval. For background launch use Launch at login after installing app to Applications.

## Source layout

- `Sources/Wallflow/WallflowApp.swift`: menu bar UI
- `Sources/Wallflow/WallpaperManager.swift`: wallpaper engine and preferences
- `Resources/Wallpapers`: six original generated starter images
- `scripts/build-app.sh`: creates macOS `.app` bundle

## Git

Repository already initialized with initial commit. Use `git status`, `git log`, `git add`, and `git commit` locally. No remote configured.

## Notes

App not compiled or run on macOS in this environment. Build and test on your Mac. The app is ad-hoc signed locally by build script; for distribution to other Macs, use Apple Developer ID signing and notarization. Folder access uses security-scoped bookmarks where available. No network use, analytics, or external services.
