#!/bin/bash
# Draws the DMG window's background from background.html with Google Chrome: background.tiff,
# 1x and 2x in one file. Run it after changing background.html; make-dmg.sh uses what it leaves.
# preview.png is the window as it should look, with the icons on it.
set -euo pipefail
cd "$(dirname "$0")"
CHROME=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
shot() {   # <html with query> <width> <height> <scale> <out>
  "$CHROME" --headless=new --user-data-dir="$TMP/profile" --disable-gpu --hide-scrollbars \
    --allow-file-access-from-files --force-device-scale-factor="$4" --window-size="$2,$3" \
    --screenshot="$5" "file://$PWD/$1" >/dev/null 2>&1
}

shot background.html 680 420 1 "$TMP/bg.png"
shot background.html 680 420 2 "$TMP/bg@2x.png"
tiffutil -cathidpicheck "$TMP/bg.png" "$TMP/bg@2x.png" -out "$TMP/bg.tiff" >/dev/null
tiffutil -lzw "$TMP/bg.tiff" -out background.tiff 2>/dev/null

shot "background.html?preview" 680 420 2 preview.png
echo "drew background.tiff and preview.png"
