#!/bin/zsh
# Builds Gig Sur from source, installs it to ~/Applications, links the `gigsur` CLI into ~/.local/bin
# and schedules a job fetch every 3 hours (07:00–22:00). Undo the last two with: gigsur setup --remove
set -euo pipefail
cd "$(dirname "$0")"

APP_DIR="$HOME/Applications/Gig Sur.app"
scripts/build-app.sh

echo "→ Installing to $APP_DIR…"
mkdir -p "$HOME/Applications"
osascript -e 'tell application id "local.gigsur.app" to quit' >/dev/null 2>&1 || true
rm -rf "$APP_DIR"
cp -R "dist/Gig Sur.app" "$APP_DIR"

"$APP_DIR/Contents/MacOS/gigsur" setup
echo "✓ Installed. Open it with:  open \"$APP_DIR\""
