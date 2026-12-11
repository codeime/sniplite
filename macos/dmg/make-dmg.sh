#!/bin/bash
# Packs sniplite.app into a disk image whose window shows the two steps of installing it:
# drag it to Applications, then run, in Terminal, the command that removes the quarantine flag.
# The background comes from render.sh; Finder arranges the window (the first run asks to let
# the terminal control Finder).
#   dmg/make-dmg.sh <sniplite.app> <out.dmg>
#
# The window is 680 x 420 below its title bar, and nothing in it is outside that, so there is
# never a scroll bar, even where Finder shows hidden files, every extension or the path bar:
#  - the background's folder is hidden, yet it is an item of the window too: it has no picture
#    and its name is a dot and a Hangul filler (which shows as nothing), under the arrow, so
#    only the dot shows, between the cards.
set -euo pipefail
APP=$1 OUT=$2
HERE=$(cd "$(dirname "$0")" && pwd)
VOL=sniplite
BLANK=$(printf '\xe3\x85\xa4')          # U+3164, Hangul filler
BG=".$BLANK"
TMP=$(mktemp -d)
DEV=""
cleanup() { [ -n "$DEV" ] && hdiutil detach "$DEV" -force -quiet || true; rm -rf "$TMP"; }
trap cleanup EXIT

# what goes in
mkdir -p "$TMP/stage/$BG"
ditto "$APP" "$TMP/stage/sniplite.app"
ln -s /Applications "$TMP/stage/Applications"
cp "$HERE/background.tiff" "$TMP/stage/$BG/background.tiff"
osascript -l JavaScript - "$TMP/stage/$BG" <<'JS' >/dev/null
ObjC.import('AppKit')
function run(argv) {
  const ws = $.NSWorkspace.sharedWorkspace
  const none = $.NSImage.alloc.initWithSize($.NSMakeSize(512, 512))      // a picture of nothing
  none.lockFocus; $.NSColor.clearColor.set; $.NSRectFill($.NSMakeRect(0, 0, 512, 512)); none.unlockFocus
  if (!ws.setIconForFileOptions(none, argv[0], 0)) throw new Error('blank icon not set')
}
JS
SetFile -a V "$TMP/stage/$BG"

# a writable image, arranged by Finder
hdiutil create -quiet -srcfolder "$TMP/stage" -volname "$VOL" -fs HFS+ -format UDRW -ov "$TMP/rw.dmg"
[ -d "/Volumes/$VOL" ] && { echo "/Volumes/$VOL is in use: eject it first" >&2; exit 1; }
DEV=$(hdiutil attach -readwrite -noverify -noautoopen "$TMP/rw.dmg" | awk '/^\/dev\//{print $1; exit}')
MNT="/Volumes/$VOL"
osascript - "$VOL" "$BG" <<'APPLESCRIPT'
on run {vol, bg}
  -- the content is 680 x 420 below a title bar of 32 points. Finder puts each item 27 points
  -- lower than it is told (macOS 26 on): the positions here are the design's less 27
  set {x, y} to {200, 120}
  tell application "Finder"
    tell disk vol
      open
      tell container window
        set current view to icon view
        set toolbar visible to false
        set statusbar visible to false
        set pathbar visible to false
        set sidebar width to 0
        set the bounds to {x, y, x + 680, y + 452}
      end tell
      set opts to the icon view options of container window
      tell opts
        set arrangement to not arranged
        set icon size to 96
        set text size to 12
        set label position to bottom
        set shows item info to false
        set shows icon preview to false
      end tell
      set background picture of opts to file (bg & ":background.tiff")
      set position of item "sniplite.app" to {180, 101}
      set position of item "Applications" to {500, 101}
      set position of item bg to {340, 128}
      close
      open
      delay 1
      tell container window to set the bounds to {x, y, x + 670, y + 442}
      delay 1
      tell container window to set the bounds to {x, y, x + 680, y + 452}
      delay 2
      close
    end tell
  end tell
end run
APPLESCRIPT
# Finder writes .DS_Store a moment later
for _ in $(seq 1 20); do [ -f "$MNT/.DS_Store" ] && break; sleep 0.5; done
sleep 1
rm -rf "$MNT/.fseventsd"
chmod -Rf go-w "$MNT" 2>/dev/null || true
sync
# Finder or Spotlight can hold the volume a moment longer
for i in 1 2 3 4 5; do hdiutil detach "$DEV" -quiet && break; [ $i = 5 ] && hdiutil detach "$DEV" -force -quiet; sleep 2; done
DEV=""

# read-only and compressed
rm -f "$OUT"
hdiutil convert -quiet "$TMP/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$OUT"
echo "packed $OUT ($(du -h "$OUT" | cut -f1))"
