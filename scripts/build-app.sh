#!/bin/zsh
# Builds dist/Gig Sur.app (app + bundled `gigsur` CLI), ad-hoc signed.
#   scripts/build-app.sh             native architecture
#   scripts/build-app.sh --universal Apple silicon + Intel (needs full Xcode)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(cat VERSION)"
ARCH_FLAGS=()
[[ "${1:-}" == "--universal" ]] && ARCH_FLAGS=(--arch arm64 --arch x86_64)

echo "→ Building Gig Sur $VERSION (release)…"
swift build -c release "${ARCH_FLAGS[@]}" --product GigSurApp
swift build -c release "${ARCH_FLAGS[@]}" --product gigsur
BIN="$(swift build -c release "${ARCH_FLAGS[@]}" --show-bin-path)"

APP="dist/Gig Sur.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/GigSurApp" "$BIN/gigsur" "$APP/Contents/MacOS/"
cp Resources/AppIcon.icns Resources/sources.json Resources/coast-ridge.png Resources/coast-waves.png AGENTS.md "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Gig Sur</string>
  <key>CFBundleDisplayName</key><string>Gig Sur</string>
  <key>CFBundleIdentifier</key><string>local.gigsur.app</string>
  <key>CFBundleExecutable</key><string>GigSurApp</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M)</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$APP"
echo "✓ Built $APP"
