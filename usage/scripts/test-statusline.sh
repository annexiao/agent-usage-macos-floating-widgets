#!/bin/bash
# Tests scripts/install-statusline.sh and statusline/usage-statusline.sh against a throwaway HOME.
# Never touches the real ~/.claude. Prints one line per check and exits 1 if any failed.
#   bash usage/scripts/test-statusline.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d) && [ -d "$T" ] || { echo "Could not make a temp folder; nothing tested." >&2; exit 1; }
H="$T/h"; mkdir -p "$H/.claude"; trap '/bin/rm -rf "$T"' EXIT
S="$H/.claude/settings.json"; SNAP="$H/.claude/usage-widget/usage-snapshot.json"; LOCK="$H/.claude/usage-widget/snapshot.lock"
fails=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: got [$2], want [$3]"; fails=$((fails + 1)); fi; }
inst() { HOME="$H" bash "$ROOT/scripts/install-statusline.sh" "$@" >/dev/null 2>&1; echo $?; }
hook() { HOME="$H" sh "$H/.claude/usage-widget/usage-statusline.sh"; }
reading() { printf '{"rate_limits":{"seven_day":{"used_percentage":%s,"resets_at":2000}}}' "$1"; }

echo '{"statusLine":{"type":"command","command":"echo PREVIOUS","padding":2},"keep":1}' > "$S"
echo '{"oauthAccount":{"emailAddress":"sam@example.com"}}' > "$H/.claude.json"
check "install over an existing status line" "$(inst)" 0
check "previous setting saved as it was" "$(jq -c . "$H/.claude/usage-widget/previous-statusline.json")" '{"type":"command","command":"echo PREVIOUS","padding":2}'
check "reinstall is fine" "$(inst)" 0
out=$(printf '%s' '{"note":"a\nb","rate_limits":{"seven_day":{"used_percentage":30,"resets_at":2000}}}' | hook)
check "previous status line still prints" "$out" PREVIOUS
check "input with an escaped newline is read" "$(jq -c .rate_limits.seven_day.used_percentage "$SNAP")" 30
check "account is the part before @" "$(jq -r .account "$SNAP")" sam
check "snapshot is private" "$(/usr/bin/stat -f '%Lp' "$SNAP")" 600
reading 20 | hook >/dev/null
check "a lower reading in the same window is dropped" "$(jq -c .rate_limits.seven_day.used_percentage "$SNAP")" 30
for i in $(seq 31 50); do reading "$i" | hook >/dev/null & done; wait
check "20 sessions at once: the highest wins" "$(jq -c .rate_limits.seven_day.used_percentage "$SNAP")" 50
# macOS 15 and later have /usr/bin/lockf; on macOS 14 the hook uses the mkdir lock tested below.
if [ -x /usr/bin/lockf ]; then
  /usr/bin/lockf -k "$LOCK" sleep 5 & holder=$!; sleep 0.3
  out=$(reading 60 | hook)
  check "another session holds the lock: this render skips the write" "$(jq -c .rate_limits.seven_day.used_percentage "$SNAP")" 50
  check "...and the previous status line still prints" "$out" PREVIOUS
  kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
  reading 61 | hook >/dev/null
  check "a killed lock holder leaves no stale lock" "$(jq -c .rate_limits.seven_day.used_percentage "$SNAP")" 61
else
  echo "skip  lockf checks (no /usr/bin/lockf on this Mac)"
fi
# Macs without /usr/bin/lockf (macOS 14 and earlier) use a mkdir lock instead.
for i in $(seq 62 81); do reading "$i" | USAGE_HOOK_NO_LOCKF=1 hook >/dev/null & done; wait
check "no lockf: 20 sessions at once, the highest wins" "$(jq -c .rate_limits.seven_day.used_percentage "$SNAP")" 81
mkdir "$LOCK.d"
out=$(reading 90 | USAGE_HOOK_NO_LOCKF=1 hook)
check "no lockf: a live session's lock is not taken" "$(jq -c .rate_limits.seven_day.used_percentage "$SNAP")" 81
check "...and the previous status line still prints" "$out" PREVIOUS
touch -t 202001010000 "$LOCK.d"; reading 91 | USAGE_HOOK_NO_LOCKF=1 hook >/dev/null; reading 92 | USAGE_HOOK_NO_LOCKF=1 hook >/dev/null
check "no lockf: a lock left by a killed render is cleared" "$(jq -c .rate_limits.seven_day.used_percentage "$SNAP")" 92
check "uninstall" "$(inst --uninstall)" 0
check "the old setting is back exactly" "$(jq -c '[.statusLine, .keep]' "$S")" '[{"type":"command","command":"echo PREVIOUS","padding":2},1]'
check "its folder is gone, snapshot included" "$([ -e "$H/.claude/usage-widget" ] && echo there || echo gone)" gone
check "the settings backup is kept" "$([ -f "$S.before-usage" ] && echo kept || echo gone)" kept
H2="$T/h2"; mkdir -p "$H2"
check "uninstall with nothing installed" "$(HOME="$H2" bash "$ROOT/scripts/install-statusline.sh" --uninstall >/dev/null 2>&1; echo $?)" 0
check "...creates no Claude settings" "$([ -e "$H2/.claude" ] && echo created || echo none)" none
mkdir "$H/.claude/usage-widget"
check "refuses a usage-widget folder it did not make" "$(inst)" 1
rmdir "$H/.claude/usage-widget"
echo '{"statusLine":{"type":"command","command":"umask"}}' > "$S"; inst >/dev/null
check "the previous status line runs with the user's umask" "$(printf '%s' '{}' | HOME="$H" sh -c 'umask 022; sh "$HOME/.claude/usage-widget/usage-statusline.sh"')" 0022
/bin/rm -rf "$H/.claude/usage-widget"
check "hook folder deleted by hand: reinstall rebuilds it" "$(inst)" 0
check "...and uninstall then works" "$(inst --uninstall)" 0
echo '{}' > "$S"
check "install with no status line" "$(inst)" 0
check "...points at the hook" "$(jq -r .statusLine.command "$S")" 'sh "$HOME/.claude/usage-widget/usage-statusline.sh"'
check "...uninstall" "$(inst --uninstall)" 0
check "no status line before: none after" "$(jq -c . "$S")" '{}'
[ "$fails" = 0 ] && echo "All passed." || { echo "$fails failed."; exit 1; }
