#!/bin/bash
# Connect the Usage widget to Claude Code's status line, keeping the user's own status line.
#   bash scripts/install-statusline.sh              install (safe to run again)
#   bash scripts/install-statusline.sh --uninstall  put the previous status line back
# What this script creates lives in ~/.claude/usage-widget/, marked as ours by an .owner file:
#   usage-statusline.sh        the hook (a copy of statusline/usage-statusline.sh)
#   previous-statusline.json   the statusLine setting from before (null if none)
#   usage-snapshot.json        written later by the hook: the reading the widget shows
#   seen-<session id>          written later by the hook: how it tells a new reply from a re-render
# Outside that folder it changes statusLine in settings.json, after backing that file up once
# (settings.json.before-usage, kept on uninstall).
# The hook runs the previous status line command afterwards, through sh -c, with the same input.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CL="$HOME/.claude"
SETTINGS="$CL/settings.json"
DIR="$CL/usage-widget"
MARK="$DIR/.owner"
HOOK="$DIR/usage-statusline.sh"
PREV="$DIR/previous-statusline.json"
OWNER="agent-usage-macos-floating-widgets"
CMD='sh "$HOME/.claude/usage-widget/usage-statusline.sh"'
umask 077
command -v jq >/dev/null || { echo "jq is needed (macOS 15 includes it; else: brew install jq). Nothing changed." >&2; exit 1; }
if [ -f "$SETTINGS" ]; then
  jq empty "$SETTINGS" 2>/dev/null || { echo "$SETTINGS is not valid JSON. Nothing changed." >&2; exit 1; }
  current=$(jq -r '.statusLine.command // empty' "$SETTINGS")
else
  current=""
fi
ours() { [ -f "$MARK" ] && [ "$(cat "$MARK")" = "$OWNER" ]; }

# Write settings.json atomically (a private temp file, then rename), keeping its permissions,
# so an interrupted run leaves the old file whole. It can hold tokens.
# A symlinked settings.json (dotfiles) is written through to its target, so the link survives.
write_settings() {
  local real mode tmp; real=$(realpath "$SETTINGS"); mode=$(/usr/bin/stat -f '%Lp' "$real"); tmp=$(mktemp "$real.XXXXXX")
  if jq "$@" "$real" > "$tmp" && [ -s "$tmp" ]; then chmod "$mode" "$tmp" && mv -f "$tmp" "$real"
  else rm -f "$tmp"; echo "Could not write $SETTINGS. Nothing changed." >&2; exit 1; fi
}
# One backup, taken before the first change and never overwritten.
backup() { [ -e "$SETTINGS.before-usage" ] || cp -p "$SETTINGS" "$SETTINGS.before-usage"; }
# Remove only the files this script made, and the folder if nothing else is in it.
remove_ours() {
  rm -f "$HOOK" "$PREV" "$DIR/usage-snapshot.json" "$DIR"/usage-snapshot.json.tmp.* "$DIR"/seen-* "$DIR/snapshot.lock" "$MARK"
  rmdir "$DIR/snapshot.lock.d" "$DIR" 2>/dev/null || true
}

if [ "${1:-}" = "--uninstall" ]; then
  if [ "$current" != "$CMD" ]; then
    case "$current" in
      *usage-widget/usage-statusline.sh*) echo "Your custom status line still calls the Usage hook; remove that from it first. Nothing changed." >&2; exit 1;;
    esac
    if ours; then remove_ours; echo "The Usage hook was not the current status line; settings.json not changed, its files removed."
    else echo "The Usage hook is not installed. Nothing changed."; fi
    exit 0
  fi
  if ! ours || [ ! -s "$PREV" ]; then
    echo "Cannot tell what the status line was before (no $PREV). Nothing changed." >&2
    echo "Your settings from before the first install: $SETTINGS.before-usage" >&2; exit 1
  fi
  backup
  if [ "$(jq -c . "$PREV")" = "null" ]; then
    write_settings 'del(.statusLine)'
  else
    write_settings --argjson s "$(cat "$PREV")" '.statusLine = $s'
  fi
  remove_ours
  echo "Status line restored."; exit 0
fi

if [ -e "$DIR" ] && ! ours; then
  echo "$DIR exists and was not made by this script. Nothing changed." >&2; exit 1
fi
if [ "$current" = "$CMD" ]; then
  # Settings point at the hook. If its folder was deleted by hand, rebuild it so the status line works
  # again; the setting from before is then unknown, so --uninstall will leave no status line.
  if [ ! -e "$DIR" ]; then
    mkdir -p "$DIR"; printf '%s\n' "$OWNER" > "$MARK"; echo null > "$PREV"
    echo "The hook's folder was missing; rebuilt it. --uninstall will now leave no status line; the one" >&2
    echo "from before the first install is in $SETTINGS.before-usage (statusLine) if you want it back." >&2
  fi
  cp "$ROOT/statusline/usage-statusline.sh" "$HOOK"; echo "Already installed; hook file updated."; exit 0
fi
case "$current" in
  *usage-widget/usage-statusline.sh*) echo "The status line already calls the Usage hook inside a custom command; not changed." >&2; exit 1;;
esac
mkdir -p "$DIR"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
printf '%s\n' "$OWNER" > "$MARK"
cp "$ROOT/statusline/usage-statusline.sh" "$HOOK"
jq -c '.statusLine // null' "$SETTINGS" > "$PREV"
backup
write_settings --arg c "$CMD" '.statusLine = ((.statusLine // {}) + {type: "command", command: $c})'
if [ -n "$current" ]; then echo "Installed. Your existing status line still runs after the hook."
else echo "Installed. Claude Code had no status line, so it stays empty; the widget gets its data."; fi
