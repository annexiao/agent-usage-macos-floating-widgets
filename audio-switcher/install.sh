#!/bin/bash
# Build Audio Switcher, install it to /Applications/Audio Switcher.app, keep a copy in build/app.noindex/, and open it.
# Run from anywhere: bash audio-switcher/install.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="Audio Switcher.app"; EXE=Audio
ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$ROOT/Info.plist")
# The shipped Config.swift is an example. Building it would give rows for devices you do not have.
# Only the two placeholder addresses count, and comment lines are ignored: a real device may well be
# called "USB Headset".
if grep -v '^[[:space:]]*//' "$ROOT/Config.swift" | grep -qE 'aa-bb-cc-dd-ee-0[12]' && [ "${ALLOW_EXAMPLE:-}" != 1 ]; then
  echo "Config.swift still holds the example devices. Fill it in first (AGENT-SETUP.md, Step 3). Nothing installed." >&2; exit 1
fi
# The app looks for blueutil in exactly these two places (Homebrew on Apple silicon / Intel), so check those.
[ -x /opt/homebrew/bin/blueutil ] || [ -x /usr/local/bin/blueutil ] \
  || echo "Note: blueutil is not installed, so Bluetooth rows cannot connect a device (brew install blueutil)." >&2
TMPB="$(mktemp -d)"
swiftc -O -o "$TMPB/$EXE" "$ROOT/main.swift" "$ROOT/Config.swift"
BIN="$TMPB/$EXE"
# Stage outside the project so Spotlight lists one Audio Switcher, not a leftover build copy too.
TMP="$(mktemp -d)"; trap '/bin/rm -rf "$TMP" "$TMPB"' EXIT
STAGE="$TMP/$APP"
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources"
cp "$ROOT/icon/Audio.icns" "$STAGE/Contents/Resources/Audio.icns"
cp "$ROOT/Info.plist" "$STAGE/Contents/Info.plist"
# Finder's Get Info shows where this app's source lives.
/usr/libexec/PlistBuddy -c "Set :NSHumanReadableCopyright Built from agent-usage-macos-floating-widgets. Source: $ROOT" "$STAGE/Contents/Info.plist"
cp "$BIN" "$STAGE/Contents/MacOS/$EXE"
xattr -cr "$STAGE"
codesign --force --deep -s - "$STAGE"
codesign -v "$STAGE"
# Replace only our own app: an unrelated app with the same name is left alone.
if [ -e "/Applications/$APP" ] && [ ! -d "/Applications/$APP" ]; then echo "/Applications/$APP is not an app bundle; nothing installed" >&2; exit 1; fi
if [ -d "/Applications/$APP" ]; then
  OLD_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "/Applications/$APP/Contents/Info.plist" 2>/dev/null || true)
  OLD_NOTE=$(/usr/libexec/PlistBuddy -c 'Print :NSHumanReadableCopyright' "/Applications/$APP/Contents/Info.plist" 2>/dev/null || true)
  # Same app built under an earlier owner id (com.example before setup Step 4) still counts as ours.
  case "$OLD_NOTE" in "Built from agent-usage-macos-floating-widgets."*) OURS=1;; *) OURS=0;; esac
  if [ "$OLD_ID" != "$ID" ] && [ "$OURS" != 1 ]; then echo "/Applications/$APP is another app ($OLD_ID); nothing installed" >&2; exit 1; fi
fi
# Quit the running copy and wait until it is gone (up to 10 s), so its binary is not replaced while it runs.
if pgrep -f "/Applications/$APP/Contents/MacOS/$EXE" >/dev/null; then
  osascript -e "tell application id \"${OLD_ID:-$ID}\" to quit" || true
  for _ in $(seq 1 20); do pgrep -f "/Applications/$APP/Contents/MacOS/$EXE" >/dev/null || break; sleep 0.5; done
  if pgrep -f "/Applications/$APP/Contents/MacOS/$EXE" >/dev/null; then echo "Audio Switcher did not quit; nothing installed" >&2; exit 1; fi
fi
# Replace, do not merge (ditto into an existing bundle keeps old files). The old copy goes to the
# Trash, and comes back if the copy fails, so a failed install leaves the working version in place.
OLD=""
if [ -e "/Applications/$APP" ]; then OLD="$HOME/.Trash/Audio-Switcher-replaced-$(date +%s).app"; mv "/Applications/$APP" "$OLD"; fi
if ! ditto --norsrc --noextattr "$STAGE" "/Applications/$APP"; then
  /bin/rm -rf "/Applications/$APP"
  if [ -n "$OLD" ]; then mv "$OLD" "/Applications/$APP"; echo "copy failed; previous version restored" >&2
  else echo "copy failed; nothing installed" >&2; fi
  exit 1
fi
cmp "$STAGE/Contents/MacOS/$EXE" "/Applications/$APP/Contents/MacOS/$EXE"
# A spare copy in the project. A folder whose name ends in .noindex is skipped by Spotlight.
/bin/rm -rf "$ROOT/build/app.noindex/$APP" && mkdir -p "$ROOT/build/app.noindex"
ditto "/Applications/$APP" "$ROOT/build/app.noindex/$APP"
open "/Applications/$APP"
echo "installed /Applications/$APP"
