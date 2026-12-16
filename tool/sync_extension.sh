#!/usr/bin/env bash
# Copies the BetterUis extension's content scripts, CSS and fonts into
# assets/ext/, so the extension repo stays the single source.
# usage: tool/sync_extension.sh [path-to-extension]   (default ../BetterAis)
set -euo pipefail
EXT="${1:-../BetterAis}"
cd "$(dirname "$0")/.."
DEST=assets/ext
FILES="hosts.js logos.js layout.js dom.js content.js loader.js avatars.js icons.js mobile.js i18n.js header.js phone.js motion.js season.js sizes.js studies.js timetable.js emails.js people.js documents.js popup.html popup.js style.css themes.css nothing.css login.css"
rm -rf "$DEST"
mkdir -p "$DEST/fonts"
for f in $FILES; do cp "$EXT/$f" "$DEST/$f"; done
cp "$EXT/icons/icon128.png" "$DEST/icon128.png"
cp "$EXT"/fonts/*.woff2 "$EXT"/fonts/LICENSE-*.txt "$DEST/fonts/"
grep -o '"version": *"[^"]*"' "$EXT/manifest.json" | sed 's/.*"\([^"]*\)"$/\1/' > "$DEST/VERSION"
echo "synced extension $(cat "$DEST/VERSION") from $EXT"
